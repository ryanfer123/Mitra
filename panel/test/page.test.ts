// @vitest-environment jsdom
// page.test.ts: runs the page's entry point (src/main.ts) in a fake browser page, the way the Mac
// app does, to check what the app can call: start / draw / lineStarted / finish / photo, and the
// messages the page posts back ("ready" once, `{ open: number }` when a card is clicked).
// Like cards.test.ts it swaps three's WebGL for a stand-in; cards are plain HTML and draw for real.
import { beforeAll, describe, expect, it, vi } from "vitest";

vi.mock("three", async (importOriginal) => {
  const real = await importOriginal<typeof import("three")>();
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

const PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==";
const posted: unknown[] = [];

beforeAll(async () => {
  document.body.innerHTML = '<div id="stage"></div><div id="guide"></div>';
  (window as unknown as { webkit: unknown }).webkit = { messageHandlers: { mitra: { postMessage: (m: unknown) => posted.push(m) } } };
  document.body.insertAdjacentHTML("beforeend", '<section id="lesson" hidden><div id="caption"></div><button id="playback"></button><button id="lesson-language"></button></section>');
  await import("../src/main.ts");
});

describe("the page's API", () => {
  it("says ready (as a plain string) once everything exists", () => {
    expect(posted).toEqual(["ready"]);
    expect(Object.keys(window.mitra!).sort()).toEqual(["draw", "finish", "lesson", "lineStarted", "mark", "photo", "start"]);
  });

  it("draws cards, fills a photo that came first, and posts the number on a click", () => {
    const api = window.mitra!;
    api.start();
    api.photo(2, PNG); // before its card
    api.draw(0, "root = Stack([a, b])");
    api.draw(0, 'a = News(1, "First", "Src", null, null)');
    api.draw(0, 'b = News(2, "Second", "Src")');
    api.lineStarted(0, 0); // 0 seconds: everything of this sentence at once
    api.photo(1, PNG); // after its card
    api.photo(3, "data:image/svg+xml;base64,PHN2Zz4="); // not allowed: ignored

    const cards = [...document.querySelectorAll<HTMLElement>(".fv-card")];
    expect(cards.map((c) => c.classList.contains("has-photo"))).toEqual([true, true]);
    cards[1]!.click();
    expect(posted.at(-1)).toEqual({ open: 2 });
  });

  it("builds the scene again, photos kept, after the GPU restores a lost context", () => {
    const api = window.mitra!;
    api.finish();
    api.start();
    api.photo(1, PNG);
    api.draw(0, "root = Stack([a])");
    api.draw(0, 'a = News(1, "Kept", "Src")');
    api.lineStarted(0, 0);
    const before = document.querySelector(".fv-card");
    const lost = new Event("webglcontextlost", { cancelable: true });
    document.getElementById("stage")!.dispatchEvent(lost);
    expect(lost.defaultPrevented).toBe(true);
    document.getElementById("stage")!.dispatchEvent(new Event("webglcontextrestored"));
    const after = document.querySelector<HTMLElement>(".fv-card");
    expect(after).not.toBe(before); // a new scene
    expect(after!.querySelector(".fv-title")!.textContent).toBe("Kept");
    expect(after!.classList.contains("has-photo")).toBe(true);
  });

  it("ignores a photo call with wrong values", () => {
    expect(() => window.mitra!.photo("x" as unknown as number, 5 as unknown as string)).not.toThrow();
  });

  it("forgets photos of the old drawing when a new drawing replaces it", () => {
    const api = window.mitra!;
    api.finish();
    api.start();
    api.draw(0, "root = Stack([a])");
    api.draw(0, 'a = News(1, "Another answer", "Src")');
    api.lineStarted(0, 0);
    const [card] = document.querySelectorAll<HTMLElement>(".fv-card");
    expect(card!.querySelector(".fv-title")!.textContent).toBe("Another answer");
    expect(card!.classList.contains("has-photo")).toBe(false);
  });

  it("renders Paper sketches and Tabs cleanly", () => {
    const api = window.mitra!;
    api.finish();
    api.start();
    api.draw(0, "root = Stack([tabs])");
    api.draw(0, 'tabs = Tabs([{value: "sketch", label: "Sketch", children: [sheet]}, {value: "notes", label: "Notes", children: [note]}])');
    api.draw(0, 'sheet = Paper("Guide", "Nearest spot", [n1, n2, a1, s1], {width: 400, height: 160})');
    api.draw(0, 'n1 = Node("Option A", [20, 40], [120, 38], "mint")');
    api.draw(0, 'n2 = Node("Option B", [240, 40], [120, 38], "sky")');
    api.draw(0, 'a1 = Arrow(n1, n2, "ink")');
    api.draw(0, 's1 = Sketch("walk 2 min", [40, 110], 16)');
    api.draw(0, 'note = Text("Closer on foot.")');
    api.lineStarted(0, 0);

    expect(document.querySelectorAll(".oui3-tab")).toHaveLength(2);
    expect(document.querySelector(".oui3-paper-heading")?.textContent).toBe("Nearest spot");
    expect(document.querySelectorAll(".oui3-node")).toHaveLength(2);
    expect(document.querySelectorAll(".oui3-arrow")).toHaveLength(1);
    expect(document.querySelector(".oui3-sketch-text")?.textContent).toBe("walk 2 min");
  });
});

it("keeps lesson actions and captions scoped to the local scene", () => {
  const api = window.mitra!;
  api.lesson("शनि", true);
  expect(document.getElementById("caption")?.textContent).toBe("शनि");
  document.getElementById("playback")!.click();
  api.lesson("", true);
  document.getElementById("playback")!.click();
  expect(document.getElementById("caption")!.hidden).toBe(true);
  expect(document.getElementById("caption")!.textContent).toBe("");
  expect(document.getElementById("playback")!.textContent).toBe("फिर सुनें");
  const language = document.getElementById("lesson-language")!;
  expect(language.lang).toBe("en");
  language.click();
  expect(posted.slice(-3)).toEqual(["stop", "hi", "en"].map(lessonAction => ({ lessonAction })));
  api.lesson("Saturn", false);
  expect(document.getElementById("caption")!.hidden).toBe(false);
  expect(document.getElementById("playback")!.textContent).toBe("Stop");
  expect(language.lang).toBe("hi");
  language.click();
  api.lesson("   ", false);
  expect(document.getElementById("caption")!.hidden).toBe(true);
  expect(document.getElementById("playback")!.textContent).toBe("Replay");
  document.getElementById("playback")!.click();
  expect(posted.slice(-2)).toEqual([{ lessonAction: "hi" }, { lessonAction: "en" }]);
  api.start();
  expect(document.getElementById("lesson")!.hidden).toBe(true);
  expect(document.body.classList.contains("planet")).toBe(false);
});


it("keeps narration inside a study card through redraws and restores the overlay for other lessons", () => {
  const api = window.mitra!;
  api.start();
  api.lesson("", false);
  api.draw(0, "root = Stack([a])");
  api.draw(0, 'a = RainCycle("en")');
  api.lineStarted(0, 0);
  api.finish();
  const controls = document.querySelector<HTMLElement>(".study #lesson")!;
  expect(controls.hidden).toBe(false);
  expect(controls.querySelector("#caption")!.textContent).toBe("");
  document.dispatchEvent(new Event("webglcontextrestored"));
  expect(document.querySelector(".study #lesson")).toBe(controls);
  api.start();
  expect(controls.parentElement).toBe(document.body);
  expect(controls.hidden).toBe(true);
});
