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
