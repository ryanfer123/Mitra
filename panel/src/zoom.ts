// zoom.ts: zooming a 3D figure in and out with a scroll, a trackpad pinch, or its + and - buttons.
//
// The big picture, from finger to picture:
//
//   two-finger scroll ─▶ macOS ─▶ web view ───────────────┐
//   pinch ─▶ PanelParts.swift, which sends it as a wheel ─┼▶ this file ─▶ OrbitControls ─▶ camera
//   click on + or - ──────────────────────────────────────┘
//
// OrbitControls is three.js's "turn it with the mouse" helper. The renderer (vendor/) makes one for
// every figure. Turning works well as it is, but zooming had two problems:
//   1. A scroll was too weak to see (a short swipe: 5%), and a pinch about ten times too strong.
//   2. There was no limit, so one pinch could put the camera INSIDE the model.
// vendor/ is a copy we never edit by hand, so we fix this from outside: catch each wheel event on its
// way down to OrbitControls, work out the zoom we want, and hand over a corrected event instead.
//
// Why buttons as well: Mitra's windows float above the app you are working in and never become the
// active one. macOS doesn't promise to deliver a pinch to such a window, but clicks always arrive.

import { labelIcon } from "./icons.ts";

/** 1 is the size the figure is first shown at. */
export const MIN_ZOOM = 0.4;
/**
 * The first view stands a bit more than 3 model-sizes (radii) away from the middle of the model, so
 * at 3x the camera is just about at its surface. Any closer and it would go inside.
 */
export const MAX_ZOOM = 3;

/** Bigger numbers mean a slower zoom. */
const SCROLL_POINTS = 300; // a swipe of 100 points makes the model about 1.4x as big
const PINCH_POINTS = 100; // a pinch arrives as percent, so the model follows the fingers

const BUTTON_STEP = 1.25; // one click on + makes the model 1.25x as big

/** OrbitControls makes the distance this much shorter for every 100 points of wheel. */
const CONTROLS_STEP = 0.95;

/** Events made here, so our own listener lets them through instead of catching them again. */
const ours = new WeakSet<Event>();
/** How far each figure is zoomed now. A figure that leaves the page is forgotten by itself. */
const zooms = new WeakMap<Element, number>();

/** How many times bigger (above 1) or smaller (below 1) this wheel event should make the model. */
function wantedFactor(event: WheelEvent): number {
  // Browsers and our Mac app both mark a pinch by saying the Control key is down.
  const points = event.ctrlKey ? PINCH_POINTS : SCROLL_POINTS;
  // Some mice count in lines instead of points. A line is about 16 points.
  const delta = event.deltaMode === WheelEvent.DOM_DELTA_LINE ? event.deltaY * 16 : event.deltaY;
  // exp() makes in and out exact opposites: scroll 50 up, then 50 down, and you are back at 1x.
  const factor = Math.exp(-delta / points);
  return Number.isFinite(factor) ? factor : 1;
}

/** Zoom one figure, inside the limits. False if it can't be zoomed now (it is still being drawn). */
function zoomBy(viewport: Element, factor: number): boolean {
  const before = zooms.get(viewport) ?? 1;
  const after = Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, before * factor));

  // OrbitControls has no "zoom to 2x" that we can call from here: it only listens to wheel events.
  // So turn its own formula around, to find the deltaY that gives exactly the zoom we want.
  const deltaY = (100 * Math.log(after / before)) / Math.log(CONTROLS_STEP);
  const event = new WheelEvent("wheel", { deltaY, bubbles: true, cancelable: true });
  ours.add(event);
  viewport.dispatchEvent(event);

  // OrbitControls calls preventDefault() on every wheel event it uses. While an answer is still
  // being drawn it is switched off and does not, and then nothing moved, so don't count it.
  if (!event.defaultPrevented) return false;
  zooms.set(viewport, after);
  const reset = viewport.parentElement?.querySelector(".zoom-reset");
  if (reset) {
    const value = Math.round(after * 100) + "%";
    if (reset.textContent !== value) reset.textContent = value;
    reset.setAttribute("aria-description", value);
  }
  return true;
}

/** Put a - and a + in the corner of a figure, unless it has them already. */
function addButtons(viewport: Element): void {
  const figure = viewport.parentElement;
  if (!figure || figure.querySelector(".fv-zoom")) return;
  const box = document.createElement("div");
  box.setAttribute("role", "group");
  box.setAttribute("aria-label", "3D view controls");
  box.className = "fv-zoom"; // looks and place: style.css
  for (const [sign, label, factor] of [
    ["\u2212", "Zoom out", 1 / BUTTON_STEP],
    ["100%", "Reset zoom", 0],
    ["+", "Zoom in", BUTTON_STEP],
  ] as const) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = sign;
    button.setAttribute("aria-label", label); // what a screen reader says
    button.title = label;
    if (!factor) {
      button.className = "zoom-reset";
      button.textContent = Math.round((zooms.get(viewport) ?? 1) * 100) + "%";
    }
    button.addEventListener("click", () => zoomBy(viewport, factor || 1 / (zooms.get(viewport) ?? 1)));
    box.append(button);
  }
  // Beside the viewport, not in it: a press inside the viewport starts turning the model.
  figure.append(box);
}

/** A per-figure toggle, offered only when the scene includes callouts. Keeping
 * labels mounted avoids losing their 3D anchor during a rotation or a voice edit. */
function syncLabels(figure: Element): void {
  // Spotlight one part without changing the model's rotation or the pen anchors.
  const tags = () => [...figure.querySelectorAll<HTMLElement>(".oui3-label-tag")];
  for (const tag of tags()) {
    const label = tag.textContent?.trim() ?? "";
    if (tag.title !== label) tag.title = label;
    if (tag.hasAttribute("aria-pressed")) continue;
    tag.tabIndex = 0;
    tag.setAttribute("role","button");
    tag.setAttribute("aria-pressed","false");
    tag.addEventListener("pointerdown", event => event.stopPropagation());
    tag.onclick = event => {
      event.stopPropagation();
      const select = tag.getAttribute("aria-pressed") !== "true";
      for (const item of tags()) item.setAttribute("aria-pressed",String(select && item === tag));
    };
    tag.onkeydown = event => {
      if (event.key === " " || event.key === "Enter") {
        event.preventDefault();
        if (!event.repeat) tag.click();
      } else if (event.key === "Escape" && tag.getAttribute("aria-pressed") === "true") {
        event.preventDefault();
        event.stopPropagation();
        tag.click();
      } else if (event.key === "ArrowRight" || event.key === "ArrowLeft") {
        const order = tags();
        const next = order[(order.indexOf(tag) + (event.key === "ArrowRight" ? 1 : -1) + order.length) % order.length];
        event.preventDefault();
        next?.focus();
        if (next !== tag && next?.getAttribute("aria-pressed") !== "true") next?.click();
      }
    };
  }
  const controls = figure.querySelector(".fv-zoom");
  if (!controls) return;
  const existing = controls.querySelector(".fv-labels");
  if (!figure.querySelector(".oui3-label-tag")) {
    existing?.remove();
    figure.classList.remove("labels-off");
    return;
  }
  if (existing) return;
  const toggle = document.createElement("button");
  toggle.type = "button";
  toggle.className = "fv-labels";
  toggle.append(labelIcon());
  toggle.setAttribute("aria-label", "Part labels");
  const sync = () => {
    const hidden = figure.classList.contains("labels-off");
    toggle.setAttribute("aria-pressed", String(!hidden));
    toggle.title = hidden ? "Show labels" : "Hide labels";
  };
  toggle.addEventListener("click", () => {
    figure.classList.toggle("labels-off");
    sync();
  });
  sync();
  controls.prepend(toggle);
}

/** Make every 3D figure in `stage` zoom well, also ones drawn later. Call the result to stop. */
export function watchZoom(stage: HTMLElement): () => void {
  const onWheel = (event: WheelEvent) => {
    if (ours.has(event) || !(event.target instanceof Element)) return;
    // Look from the whole figure, so scrolling with the pointer on a button works too.
    const viewport = event.target.closest(".oui3-figure")?.querySelector(".oui3-figure-viewport");
    if (!viewport) return; // over a card or some text: let the page scroll
    event.stopPropagation(); // OrbitControls must not see the original as well
    if (zoomBy(viewport, wantedFactor(event))) event.preventDefault(); // zoomed, so don't scroll too
  };
  // `capture` means we see the event on its way DOWN the page, before the figure does.
  // `passive: false` is what allows preventDefault().
  stage.addEventListener("wheel", onWheel, { capture: true, passive: false });

  // Figures appear while the answer streams in, so look again whenever something is added.
  const addMissing = () => {
    stage.querySelectorAll(".oui3-figure-viewport").forEach(addButtons);
    stage.querySelectorAll(".oui3-figure").forEach(syncLabels);
    // A clamped title still exposes its full wording on hover as the scene streams.
    stage.querySelectorAll<HTMLElement>(".oui3-figure-title").forEach(title => {
      const full = title.textContent?.trim() ?? "";
      if (title.title !== full) title.title = full;
      const figure = title.closest(".oui3-figure");
      if (figure && figure.getAttribute("aria-label") !== full) {
        figure.setAttribute("aria-label", full);
        figure.classList.toggle("space-scene", /\b(?:planet|orbit|moon|saturn|solar system)\b|शनि|चाँद|चंद्र|ग्रह|कक्षा/i.test(full));
      }
    });
  };
  const added = new MutationObserver(addMissing);
  added.observe(stage, { childList: true, subtree: true });
  addMissing();

  return () => {
    stage.removeEventListener("wheel", onWheel, { capture: true });
    added.disconnect();
  };
}
