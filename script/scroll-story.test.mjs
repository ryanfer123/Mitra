import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { test } from "node:test";

const { JSDOM } = createRequire(new URL("../panel/package.json", import.meta.url))("jsdom");
const asset = name => readFileSync(new URL("../site/" + name, import.meta.url), "utf8");

function open(t, { search = "", sceneHeight = 600, still = false } = {}) {
  const { window: win } = new JSDOM(asset("index.html"), {
    url: "https://mitra-mac.vercel.app/" + search, runScripts: "outside-only", pretendToBeVisual: true
  });
  t.after(() => win.close());
  win.matchMedia = () => ({ matches: still, addEventListener() {} });
  win.IntersectionObserver = class { observe() {} disconnect() {} };
  Object.defineProperty(win.HTMLElement.prototype, "offsetHeight", { get: () => sceneHeight });
  const section = win.document.querySelector("#integrations");
  // 800px window, with a 2400px ride that begins 5000px down the page.
  win.innerHeight = 800;
  let y = 0;
  Object.defineProperty(win, "scrollY", { get: () => y });
  section.getBoundingClientRect = () => ({ top: 5000 - y, height: 3200 });
  const go = top => { y = top; win.dispatchEvent(new win.Event("scroll")); };
  win.scrollTo = ({ top }) => go(top);
  win.eval(asset("site.js"));
  const stop = () => win.document.querySelector("[data-service][aria-pressed=true]").dataset.service;
  const panels = () => [...win.document.querySelectorAll(".stops article:not([hidden])")].map(a => a.id);
  return { win, section, go, stop, panels, at: () => y };
}

test("scrolling rides through every integration in both directions", t => {
  const { section, go, stop, panels } = open(t);
  assert.ok(section.classList.contains("scrolls"));
  const ride = [[5000, "search"], [5700, "voice"], [6300, "studio"], [7300, "indus"], [9000, "indus"], [5700, "voice"], [0, "search"]];
  for (const [top, expected] of ride) {
    go(top);
    assert.equal(stop(), expected);
    assert.deepEqual(panels(), ["stop-" + expected]);
  }
});

test("choosing a stop travels there and keeps the link shareable", t => {
  const { win, go, stop, at } = open(t);
  go(5000);
  win.document.querySelector("[data-service=studio]").click();
  assert.equal(stop(), "studio");
  assert.ok(at() > 6200 && at() < 6800);
  assert.equal(new URL(win.location.href).searchParams.get("service"), "studio");
  win.dispatchEvent(new win.Event("scrollend"));
  assert.equal(stop(), "studio");
});

test("small screens and reduced motion keep the buttons without pinning", t => {
  for (const options of [{ sceneHeight: 900 }, { still: true }]) {
    const { win, section, go, stop } = open(t, options);
    assert.ok(!section.classList.contains("scrolls"));
    win.document.querySelector("[data-service=indus]").click();
    go(5000);
    assert.equal(stop(), "indus");
    assert.equal(win.document.querySelector(".stops").getAttribute("aria-live"), "polite");
  }
});

test("a shared link opens at its stop", async t => {
  const { win, stop, at } = open(t, { search: "?service=voice#integrations" });
  if (win.document.readyState !== "complete") await new Promise(done => win.addEventListener("load", done));
  assert.equal(stop(), "voice");
  assert.ok(at() > 5600 && at() < 6200);
});
