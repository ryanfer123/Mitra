// @vitest-environment jsdom
// anchors.test.ts: every named part of a drawing can be found by the pen (src/anchors.ts), drawn
// with the REAL renderer: built-in parts and Mitra's own cards carry their statement's name, a Day's
// stops are `day1.1` ..., and the page reports only parts that can be seen, with their boxes.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("three", async (importOriginal) => {
  const real = await importOriginal<typeof import("three")>();
  // Any method you call on it does nothing; any property you read is a harmless function.
  class FakeWebGLRenderer {
    domElement = document.createElement("canvas");
    constructor() {
      return new Proxy(this, {
        get: (target, key) => (key in target ? (target as Record<PropertyKey, unknown>)[key] : () => {}),
        set: (target, key, value) => {
          (target as Record<PropertyKey, unknown>)[key] = value;
          return true;
        },
      });
    }
  }
  return { ...real, WebGLRenderer: FakeWebGLRenderer };
});

import { createRenderer, type Renderer } from "../vendor/threejs-lang.mjs";
import { readAnchors, tagAnchors, watchAnchors } from "../src/anchors.ts";
import { library } from "../src/library.ts";

let stage: HTMLElement;
let renderer: Renderer;

beforeEach(() => {
  tagAnchors(library);
  tagAnchors(library); // a second time changes nothing
  document.body.innerHTML = '<div id="stage"></div>';
  stage = document.getElementById("stage")!;
  renderer = createRenderer(stage, { library, fontUrl: null });
});

afterEach(() => renderer.dispose());

/** jsdom lays nothing out, so every element gets a box from its place in the page. */
function fakeLayout(): void {
  let y = 0;
  for (const el of stage.querySelectorAll<HTMLElement>("*")) {
    const top = (y += 10);
    el.getBoundingClientRect = () => ({ left: 5, top, right: 105, bottom: top + 40, width: 100, height: 40, x: 5, y: top, toJSON() {} }) as DOMRect;
  }
}

const TRIP = `root = Stack([intro, day1])
intro = Card("Kyoto", [Text("Three days")])
day1 = Day(1, "Higashiyama", "Old lanes", [{title: "Kiyomizu", when: "Morning"}, {title: "Gion", when: "Evening"}])`;

describe("anchors", () => {
  it("names every part after its statement and each stop of a day after its number", () => {
    renderer.update(TRIP, false);
    const names = [...stage.querySelectorAll("[data-anchor]")].map((e) => e.getAttribute("data-anchor"));
    expect(names).toEqual(expect.arrayContaining(["root", "intro", "day1", "day1.1", "day1.2"]));
  });

  it("reports boxes only for parts that can be seen, the outermost part of a name first", () => {
    renderer.update(TRIP, false);
    fakeLayout();
    const anchors = readAnchors(stage);
    expect(Object.keys(anchors)).toEqual(expect.arrayContaining(["intro", "day1", "day1.1", "day1.2"]));
    expect(anchors.intro).toHaveLength(4);
    const intro = stage.querySelector('[data-anchor="intro"]')!.getBoundingClientRect();
    expect(anchors.intro).toEqual([intro.left, intro.top, intro.width, intro.height]);
    // Scrolled far out of sight: gone.
    const gion = stage.querySelector<HTMLElement>('[data-anchor="day1.2"]')!;
    gion.getBoundingClientRect = () => ({ left: 0, top: 5000, right: 10, bottom: 5040, width: 10, height: 40, x: 0, y: 5000, toJSON() {} }) as DOMRect;
    expect(readAnchors(stage)["day1.2"]).toBeUndefined();
  });

  it("tells the app only when something moved, and sleeps when nothing does", async () => {
    vi.useFakeTimers();
    const posted: unknown[] = [];
    const stop = watchAnchors(stage, (a) => posted.push(a), 100, 500);
    renderer.update(TRIP, false); // the page changes: the watch wakes up
    fakeLayout();
    await Promise.resolve(); // the change is noticed
    vi.advanceTimersByTime(350);
    expect(posted).toHaveLength(1);
    // Nothing moves: it goes back to sleep and looks no more.
    vi.advanceTimersByTime(1000);
    expect(vi.getTimerCount()).toBe(0);
    // A card slides: the end of its movement wakes the watch, and the new place is sent.
    const day = stage.querySelector<HTMLElement>('[data-anchor="day1"]')!;
    day.getBoundingClientRect = () => ({ left: 300, top: 20, right: 400, bottom: 60, width: 100, height: 40, x: 300, y: 20, toJSON() {} }) as DOMRect;
    day.dispatchEvent(new Event("transitionend", { bubbles: true }));
    vi.advanceTimersByTime(150);
    expect(posted).toHaveLength(2);
    expect((posted[1] as Record<string, number[]>).day1).toEqual([300, 20, 100, 40]);
    stop();
    vi.useRealTimers();
  });
});
