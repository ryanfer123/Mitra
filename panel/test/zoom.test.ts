// @vitest-environment jsdom
// zoom.test.ts: checks zooming a 3D figure (src/zoom.ts) against three's REAL camera controls, the same
// ones the renderer uses. Only the figure around them is a stand-in: jsdom has no WebGL, and zooming
// needs none, because it only moves the camera nearer or further away.
import { PerspectiveCamera } from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { MAX_ZOOM, MIN_ZOOM, watchZoom } from "../src/zoom.ts";

const START = 10; // how far the camera stands from the model before anyone zooms

let stage: HTMLElement;
let stop: () => void;

/** The parts of the renderer's Figure that zooming touches: figure > viewport, camera, controls. */
function addFigure() {
  const figure = document.createElement("figure");
  figure.className = "oui3-figure";
  const viewport = document.createElement("div");
  viewport.className = "oui3-figure-viewport";
  figure.append(viewport);
  stage.append(figure);
  const camera = new PerspectiveCamera();
  camera.position.set(0, 0, START);
  const controls = new OrbitControls(camera, viewport);
  return {
    figure,
    viewport,
    controls,
    /** How many times bigger the model looks than at the start. */
    zoom: () => START / camera.position.distanceTo(controls.target),
  };
}

function wheel(target: Element, deltaY: number, more: WheelEventInit = {}) {
  const event = new WheelEvent("wheel", { deltaY, bubbles: true, cancelable: true, ...more });
  target.dispatchEvent(event);
  return event;
}

beforeEach(() => {
  document.body.innerHTML = '<div id="stage"></div>';
  stage = document.getElementById("stage")!;
  stop = watchZoom(stage);
});
afterEach(() => stop());

describe("two-finger scroll", () => {
  it("zooms enough to notice with one short swipe", () => {
    const { viewport, zoom } = addFigure();
    for (let i = 0; i < 8; i++) wheel(viewport, -12);
    expect(zoom()).toBeGreaterThan(1.25);
    expect(zoom()).toBeLessThan(1.6);
  });

  it("comes back to where it started when scrolled back", () => {
    const { viewport, zoom } = addFigure();
    wheel(viewport, -90);
    wheel(viewport, 90);
    expect(zoom()).toBeCloseTo(1);
  });
});

describe("pinch", () => {
  // The app sends a pinch of 3% as deltaY -3 with ctrlKey, the way browsers do (PanelParts.swift).
  it("follows the fingers: a 24% pinch makes the model about 24% bigger", () => {
    const { viewport, zoom } = addFigure();
    for (let i = 0; i < 8; i++) wheel(viewport, -3, { ctrlKey: true });
    expect(zoom()).toBeGreaterThan(1.2);
    expect(zoom()).toBeLessThan(1.35);
  });
});

describe("limits", () => {
  it("never goes inside the model, and zooms out again at once", () => {
    const { viewport, zoom } = addFigure();
    for (let i = 0; i < 50; i++) wheel(viewport, -100);
    expect(zoom()).toBeCloseTo(MAX_ZOOM);
    wheel(viewport, 60);
    expect(zoom()).toBeLessThan(MAX_ZOOM * 0.9);
  });

  it("never shrinks the model to a dot", () => {
    const { viewport, zoom } = addFigure();
    for (let i = 0; i < 50; i++) wheel(viewport, 100);
    expect(zoom()).toBeCloseTo(MIN_ZOOM);
  });

  it("keeps a separate zoom for every figure", () => {
    const first = addFigure();
    const second = addFigure();
    for (let i = 0; i < 50; i++) wheel(first.viewport, -100);
    wheel(second.viewport, -30);
    expect(second.zoom()).toBeGreaterThan(1);
    expect(second.zoom()).toBeLessThan(1.3);
  });
});

describe("the + and - buttons", () => {
  /** A MutationObserver adds the buttons, and it runs just after the current code. */
  const settle = () => new Promise((done) => setTimeout(done, 0));
  const button = (figure: Element, label: string) => figure.querySelector<HTMLButtonElement>(`button[aria-label="${label}"]`)!;

  it("zoom in and out with a click, inside the same limits", async () => {
    const { figure, zoom } = addFigure();
    await settle();
    button(figure, "Zoom in").click();
    expect(zoom()).toBeGreaterThan(1.2);
    button(figure, "Zoom out").click();
    expect(zoom()).toBeCloseTo(1);
    for (let i = 0; i < 30; i++) button(figure, "Zoom in").click();
    expect(zoom()).toBeCloseTo(MAX_ZOOM);
  });

  it("reports and resets zoom after both wheel and button input", async () => {
    const { figure, viewport, zoom } = addFigure();
    await settle();
    const reset = button(figure, "Reset zoom");
    button(figure, "Zoom in").click();
    expect(reset.textContent).toBe("125%");
    wheel(viewport, -100);
    expect(reset.textContent).toBe(Math.round(zoom() * 100) + "%");
    reset.click();
    expect(zoom()).toBeCloseTo(1);
    expect(reset.textContent).toBe("100%");
  });

  it("are added once to every figure, outside the part that turns when dragged", async () => {
    const first = addFigure();
    await settle();
    const second = addFigure();
    await settle();
    for (const { figure, viewport } of [first, second]) {
      expect(figure.querySelectorAll("button")).toHaveLength(3);
      expect(viewport.querySelectorAll("button")).toHaveLength(0);
    }
  });

  it("zoom the figure too when scrolling with the pointer on a button", async () => {
    const { figure, zoom } = addFigure();
    await settle();
    wheel(button(figure, "Zoom in"), -60);
    expect(zoom()).toBeGreaterThan(1.1);
  });
});

describe("what it leaves alone", () => {
  it("does not count zooming while the answer is still being drawn", () => {
    const { viewport, controls, zoom } = addFigure();
    controls.enabled = false; // the renderer does this while streaming
    for (let i = 0; i < 50; i++) expect(wheel(viewport, -100).defaultPrevented).toBe(false);
    expect(zoom()).toBeCloseTo(1);
    controls.enabled = true;
    for (let i = 0; i < 50; i++) wheel(viewport, -100);
    expect(zoom()).toBeCloseTo(MAX_ZOOM); // the lost ones did not use up any of the range
  });

  it("lets the page scroll when the pointer is not over a figure", () => {
    const { zoom } = addFigure();
    const card = document.createElement("div");
    stage.append(card);
    expect(wheel(card, -100).defaultPrevented).toBe(false);
    expect(zoom()).toBeCloseTo(1);
  });

  it("ignores numbers that make no sense", () => {
    const { viewport, zoom } = addFigure();
    const odd = new WheelEvent("wheel", { bubbles: true, cancelable: true });
    Object.defineProperty(odd, "deltaY", { value: Number.NaN });
    viewport.dispatchEvent(odd);
    expect(zoom()).toBeCloseTo(1);
  });
});

it("exposes a long streamed figure title in full, including Indic clusters", async () => {
  const { figure } = addFigure();
  const title = document.createElement("div");
  title.className = "oui3-figure-title";
  title.textContent = "विद्युत मोटर";
  figure.prepend(title);
  await Promise.resolve();
  expect(title.title).toBe(title.textContent);
  title.textContent += " और उसके विभिन्न हिस्सों की कार्यप्रणाली";
  await Promise.resolve();
  expect(title.title).toBe(title.textContent);
  expect(figure.querySelectorAll(".fv-zoom")).toHaveLength(1);
});

it("offers a local label toggle only for figures with callouts", async () => {
  const first = addFigure();
  const second = addFigure();
  const tag = document.createElement("span");
  tag.className = "oui3-label-tag";
  first.viewport.append(tag);
  await Promise.resolve();
  const toggle = first.figure.querySelector<HTMLButtonElement>(".fv-labels")!;
  expect(toggle.getAttribute("aria-pressed")).toBe("true");
  expect(second.figure.querySelector(".fv-labels")).toBeNull();
  toggle.click();
  expect(toggle.getAttribute("aria-pressed")).toBe("false");
  expect(first.figure.classList.contains("labels-off")).toBe(true);
  expect(second.figure.classList.contains("labels-off")).toBe(false);
  expect(first.viewport.contains(tag)).toBe(true);
  tag.remove();
  await Promise.resolve();
  expect(first.figure.classList.contains("labels-off")).toBe(false);
  expect(toggle.isConnected).toBe(false);
});

it("reserves astronomical backgrounds for space lessons", async () => {
  const { figure } = addFigure();
  const title = document.createElement("figcaption");
  title.className = "oui3-figure-title";
  title.textContent = "Earth and Moon";
  figure.append(title);
  await Promise.resolve();
  expect(figure.classList.contains("space-scene")).toBe(true);
  expect(figure.getAttribute("aria-label")).toBe(title.textContent);
  title.textContent = "Electric motor";
  await Promise.resolve();
  expect(figure.classList.contains("space-scene")).toBe(false);
});

it("keeps the target pin selected on arrow navigation and clears it on Escape",async()=>{
  const {viewport}=addFigure();
  const pins=["केंद्र","परमाणु"].map(label=>{
    const pin=document.createElement("span");
    pin.className="oui3-label-tag";
    pin.textContent=label;
    viewport.append(pin);
    return pin;
  });
  await Promise.resolve();
  pins[1]!.click();
  pins[0]!.dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowRight"}));
  expect(pins[1]!.getAttribute("aria-pressed")).toBe("true");
  pins[1]!.dispatchEvent(new KeyboardEvent("keydown",{key:"Escape"}));
  expect(pins[1]!.getAttribute("aria-pressed")).toBe("false");
  expect(pins[1]!.title).toBe("परमाणु");
});
