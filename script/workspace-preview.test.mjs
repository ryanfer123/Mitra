import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { test } from "node:test";

const { JSDOM } = createRequire(new URL("../panel/package.json", import.meta.url))("jsdom");
const asset = name => readFileSync(new URL("../site/" + name, import.meta.url), "utf8");

test("workspace preview keeps time across swaps and resets on navigation", t => {
  const dom = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/?example=workspace#examples",
    runScripts: "outside-only",
    pretendToBeVisual: true
  });
  t.after(() => dom.window.close());
  const win = dom.window;
  win.matchMedia = () => ({ matches: false, addEventListener() {} });
  win.IntersectionObserver = class { observe() {} };
  let now = 0, id = 0;
  const intervals = new Map();
  win.performance.now = () => now;
  win.setInterval = fn => { intervals.set(++id, fn); return id; };
  win.clearInterval = key => intervals.delete(key);
  const advance = ms => {
    now += ms;
    for (const tick of intervals.values()) tick();
  };
  const find = selector => win.document.querySelector(selector);
  const time = () => find(".focus-time time").textContent;

  win.eval(asset("site.js"));
  assert.equal(find(".workspace-demo").hidden, false);
  assert.equal(time(), "25:00");
  advance(3000);
  assert.equal(time(), "24:57");
  find("#focus-toggle").click();
  advance(5000);
  assert.equal(time(), "24:57");
  find("#swap-apps").click();
  assert.ok(find(".workspace-demo").classList.contains("swapped"));
  assert.match(find("#pair-position").textContent, /Clock on the left/);
  find("#focus-toggle").click();
  advance(2000);
  assert.equal(time(), "24:55");
  find("#focus-end").click();
  assert.equal(time(), "0:00");
  find("#focus-toggle").click();
  assert.equal(time(), "25:00");
  advance(1500001);
  assert.equal(time(), "0:00");
  find("[data-example=weather]").click();
  assert.ok(find(".workspace-demo").hidden);
  find("[data-example=workspace]").click();
  assert.equal(time(), "25:00");
  assert.ok(!find(".workspace-demo").classList.contains("swapped"));
  assert.equal(new URL(win.location.href).searchParams.get("example"), "workspace");
  find(".more-examples").click();
  find("[data-example=clock]").click();
  assert.equal(find(".stopwatch").hidden, false);
  assert.equal(find(".selection-pointer").getAttribute("aria-hidden"), "true");
  assert.equal(new URL(win.location.href).searchParams.get("example"), "clock");
  find(".timer-toggle").click();
  advance(1200);
  assert.equal(find(".elapsed").textContent, "00:01.2");
  find("[data-example=workspace]").click();
  advance(2000);
  assert.equal(find(".elapsed").textContent, "00:01.2");
  assert.equal(time(), "24:58");
});

test("Cowork types in order, stops on navigation and respects reduced motion", t => {
  const {window: win} = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/?example=cowork#examples",
    runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  const motion = {matches:false, addEventListener() {}};
  win.matchMedia = () => motion;
  win.IntersectionObserver = class { observe() {} };
  win.eval(asset("site.js"));
  const panel = win.document.querySelector(".cowork-demo");
  const play = panel.querySelector("#play-cowork");
  const [web, lookup] = panel.querySelectorAll(".search-preview");
  let pending;
  win.setTimeout = (fn) => (pending = fn);
  win.clearTimeout = key => { if (pending === key) pending = undefined; };
  assert.equal(panel.hidden, false);
  play.click();
  pending();
  assert.equal(web.textContent, "m");
  assert.equal(lookup.textContent, "");
  play.click();
  assert.equal(pending, undefined);
  motion.matches = true;
  play.click();
  pending();
  assert.equal(web.textContent, "monsoon in Mumbai");
  pending();
  assert.equal(panel.dataset.submit, "move");
  pending();
  assert.equal(panel.dataset.submit, "press");
  assert.ok(web.nextElementSibling.classList.contains("pending"));
  pending();
  assert.equal(panel.dataset.submit, undefined);
  assert.ok(!web.nextElementSibling.classList.contains("pending"));
  pending();
  assert.equal(panel.dataset.step, "lookup");
  pending();
  assert.equal(lookup.textContent, "monsoon");
  pending();
  pending();
  assert.equal(play.textContent, "Replay preview");
  play.click();
  win.document.querySelector("[data-example=weather]").click();
  assert.equal(panel.dataset.step, undefined);
  assert.equal(play.textContent, "Play preview");
  assert.equal(panel.hidden, true);
});

test("the demo restores a paused chapter and shares deliberate jumps without losing the example", t => {
  const {window: win} = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/?example=clock&chapter=timer#demo",
    runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({matches:true, addEventListener() {}});
  win.IntersectionObserver = class { observe() {} };
  const find = selector => win.document.querySelector(selector);
  const video = find("video");
  let plays = 0;
  video.play = async () => { plays++; };
  video.scrollIntoView = () => {};
  win.eval(asset("site.js"));
  assert.equal(plays, 0);
  assert.equal(video.currentTime, 26.2);
  assert.equal(find(".cover").hidden, true);
  assert.equal(find(".chapters [aria-current]").dataset.chapter, "timer");
  find("[data-chapter=dictation]").click();
  assert.equal(plays, 1);
  assert.equal(video.currentTime, 40.8);
  assert.equal(win.location.search, "?example=clock&chapter=dictation");
  video.dispatchEvent(new win.Event("ended"));
  assert.equal(find(".cover").hidden, false);
  assert.equal(win.location.search, "?example=clock");
  find(".watch").click();
  assert.equal(video.currentTime, 0);
});

test("the local icon example switches tabs and resets without offering a fixture command", t => {
  const {window: win} = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/?example=reader#examples",
    runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({matches: true, addEventListener() {}});
  win.IntersectionObserver = class { observe() {} };
  win.eval(asset("site.js"));
  const find = selector => win.document.querySelector(selector);
  assert.equal(find(".reader-demo").hidden, false);
  assert.equal(find(".copy-request").hidden, true);
  find("#reader-select").click();
  assert.equal(find(".reader-result").textContent, "Home is selected");
  assert.match(find("#example-prompt").textContent, /folder icon/);
  assert.equal(find("[data-section=home]").getAttribute("aria-pressed"), "true");
  find("#reader-select").click();
  assert.equal(find(".reader-result").textContent, "Files is selected");
  assert.match(find("#example-prompt").textContent, /Reading Queue tab on the right/);
  find("#reader-select").click();
  assert.equal(find(".reader-result").textContent, "Reading Queue is selected");
  assert.equal(win.document.querySelectorAll(".reader-tabs [aria-pressed=true]").length, 1);
  find("[data-section=library]").click();
  assert.equal(find(".reader-result").textContent, "Library is selected");
  find("[data-section=home]").click();
  find("[data-example=cowork]").click();
  assert.equal(find(".copy-request").hidden, false);
  find("[data-example=reader]").click();
  assert.equal(find(".reader-result").textContent, "Library is selected");
  assert.equal(find("#reader-select").textContent, "Select Home");
});

test("the Mumbai film opens on request and stops when moving to the Hindi recording", async t => {
  const {window: win} = new JSDOM(asset("index.html"), {
    url:"https://mitra-mac.vercel.app/", runScripts:"outside-only", pretendToBeVisual:true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({matches:true, addEventListener() {}});
  win.IntersectionObserver = class { observe() {} };
  const dialog = win.document.querySelector("#film");
  const short = dialog.querySelector("video");
  dialog.showModal = () => { dialog.open = true; };
  dialog.close = () => { dialog.open = false; dialog.dispatchEvent(new win.Event("close")); };
  let playing = false;
  short.play = async () => { playing = true; };
  short.pause = () => { playing = false; };
  win.eval(asset("site.js"));
  assert.equal(playing, false);
  for (const play of win.document.querySelectorAll("[data-film]")) {
    play.click();
    assert.equal(dialog.open, true);
    assert.equal(playing, true);
    dialog.querySelector('a[href="#languages"]').click();
    assert.equal(dialog.open, false);
    assert.equal(playing, false);
  }
  assert.ok(dialog.querySelector('track[src="journey.vtt"]'));
  assert.ok(dialog.querySelector('source[src="journey.mp4"]'));
  assert.ok(dialog.querySelector('a[href="mumbai.mp4"]'));
  const chapters = dialog.querySelectorAll("[data-seek]");
  assert.equal(chapters.length, 6);
  win.document.querySelector("[data-film]").click();
  for (const button of chapters) {
    button.click();
    assert.equal(short.currentTime, Number(button.dataset.seek));
    assert.equal(button.getAttribute("aria-current"), "time");
    assert.equal(dialog.querySelectorAll("[aria-current=time]").length, 1);
  }
  short.currentTime = 29;
  short.dispatchEvent(new win.Event("timeupdate"));
  assert.equal(chapters[1].getAttribute("aria-current"), "time");
});

test("shortcut previews show the correct keys and instructions without capturing key presses", t => {
  const {window: win} = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/#shortcuts", runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({matches:true, addEventListener() {}});
  win.eval(asset("site.js"));
  const all = selector => Array.from(win.document.querySelectorAll(selector));
  const check = (index, keys, tip) => {
    assert.deepEqual(all(".keyboard .pressed").map(key => key.textContent), keys);
    assert.deepEqual(all("[data-keys][aria-pressed=true]"), [all("[data-keys]")[index]]);
    const visible = all("#key-tip p:not([hidden])");
    assert.equal(visible.length, 1);
    assert.match(visible[0].textContent, tip);
  };
  check(0, ["⌥", "Space"], /water cycle/);
  all("[data-keys]")[1].click();
  check(1, ["⌃", "⌥"], /Release to send/);
  assert.ok(win.document.dispatchEvent(new win.KeyboardEvent("keydown", {key:"Escape", cancelable:true})));
  check(1, ["⌃", "⌥"], /interrupt/);
  all("[data-keys]")[2].click();
  check(2, ["esc"], /clear/);
});

function previewPage(t, query = "") {
  const {window: win} = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/" + query, runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({matches:true, addEventListener() {}});
  win.eval(asset("site.js"));
  return {win, find: selector => win.document.querySelector(selector)};
}

test("the recorded exchange follows the speaker and stops when the film opens", async t => {
  const {win, find} = previewPage(t);
  const recording = find("#exchange");
  let paused = true;
  Object.defineProperty(recording, "paused", {get: () => paused});
  recording.play = async () => { paused = false; recording.dispatchEvent(new win.Event("play")); };
  recording.pause = () => { paused = true; recording.dispatchEvent(new win.Event("pause")); };
  const button = find(".hear-phrase");
  assert.equal(recording.preload, "none");
  button.click();
  assert.equal(find(".postcard-scene").dataset.speaker, "English");
  recording.currentTime = 2.1;
  recording.dispatchEvent(new win.Event("timeupdate"));
  assert.equal(find(".postcard-scene").dataset.speaker, "Hindi");
  find("#film").showModal = () => {};
  find("#film video").play = async () => {};
  find(".film-start").click();
  assert.equal(paused, true);
  assert.equal(recording.currentTime, 0);
  assert.equal(button.getAttribute("aria-pressed"), "false");
  recording.play = async () => { throw new Error("unavailable"); };
  button.click();
  await Promise.resolve();
  assert.match(find(".phrase-error").textContent, /retry/);
});

test("the explainer restores shared requests and keeps a single matching result", t => {
  const {win, find} = previewPage(t, "?route=rainbow&example=trip#how");
  assert.equal(find(".ticket article:not([hidden])").id, "route-rainbow");
  for (const id of ["cowork", "phrase", "rainbow"]) {
    find('[data-route="' + id + '"]').click();
    const active = find('.routes button[aria-pressed="true"]');
    const result = find(".ticket article:not([hidden])");
    assert.equal(active.dataset.route, id);
    assert.equal(result.id, active.getAttribute("aria-controls"));
    assert.equal(win.document.querySelectorAll(".ticket article:not([hidden])").length, 1);
    const link = result.querySelector("a");
    assert.ok(find(link.hash));
    if (id !== "phrase") assert.ok(find('[data-example="' + new URL(link.href).searchParams.get("example") + '"]'));
    assert.equal(new URL(win.location.href).searchParams.get("example"), "trip");
  }
  win.history.replaceState({}, "", "?route=unknown");
  win.dispatchEvent(new win.PopStateEvent("popstate"));
  assert.equal(find(".ticket article:not([hidden])").id, "route-phrase");
});

test("example arrows wrap and keep the menu, preview and shared URL in sync", t => {
  const {win, find} = previewPage(t);
  const menu = find("#choose-example");
  for (const [step, id] of [[-1, "rainbow"], [1, "cowork"], [1, "trip"], [-1, "cowork"]]) {
    find('[data-shift="' + step + '"]').click();
    assert.equal(menu.value, id);
    assert.equal(find("[data-shot]:not([hidden])").dataset.shot, id);
    assert.equal(new URL(win.location.href).searchParams.get("example") ?? "cowork", id);
    assert.match(find(".more-examples").textContent, id === "rainbow" ? /6 more/ : /7 more/);
  }
});

test("integration stops restore from links and cue the right scenes without autoplay", t => {
  const {win, find} = previewPage(t, "?service=studio&route=language#integrations");
  const film = find("#film");
  const video = find("#film video");
  let plays = 0;
  film.showModal = () => { film.open = true; };
  video.play = async () => { plays++; };
  assert.equal(find(".stops article:not([hidden])").id, "stop-studio");
  assert.equal(find("#route-language").hidden, false);
  for (const [id, time] of [["search",80.166], ["voice",88.166], ["studio",95.166], ["indus",107.166]]) {
    const before = plays;
    find('[data-service="' + id + '"]').click();
    const active = find('.line-map [aria-pressed="true"]');
    const visible = find(".stops article:not([hidden])");
    assert.equal(visible.id, "stop-" + id);
    assert.equal(active.getAttribute("aria-controls"), visible.id);
    assert.equal(win.document.querySelectorAll(".stops article:not([hidden])").length, 1);
    assert.equal(plays, before);
    assert.equal(new URL(win.location.href).searchParams.get("route"), "language");
    visible.querySelector("[data-film]").click();
    assert.equal(plays, before + 1);
    assert.equal(video.currentTime, time);
    assert.match(find('#film [aria-current="time"]').textContent, /Integrations/);
    film.open = false;
  }
  find("#route-language button").click();
  assert.equal(video.currentTime, 31.58);
  assert.match(find('#film [aria-current="time"]').textContent, /Sarvam voice/);
  win.history.replaceState({}, "", "?service=missing");
  win.dispatchEvent(new win.PopStateEvent("popstate"));
  assert.equal(find(".stops article:not([hidden])").id, "stop-search");
});
