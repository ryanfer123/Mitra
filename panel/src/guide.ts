// guide.ts: the cursor that glides to the newest label while the voice talks about it.
// Fits in: src/main.ts creates one for the page. index.html holds the arrow, and style.css its look. The renderer draws every label with a small
// anchor circle (class .oui3-label-dot) on the part it points at. We do not change the renderer:
// we watch for a new anchor circle, then glide our own arrow (a fixed-position <div>) to it. It leans
// into the movement, leaves a trail of sparkles, and gives a small bounce when it arrives.
//
// Cost: the arrow only moves while something is moving. A requestAnimationFrame loop starts when a
// new label shows up, follows it while the camera is still settling, and stops by itself once
// everything has been still for a moment. An idle panel runs no loop at all.

/**
 * Move `from` toward `to` the way a spring-less ease does: each moment closes a fixed share of the
 * remaining gap. With tau = 0.1 s about 95% of the gap is closed in 0.3 s, at any frame rate.
 */
export function approach(from: number, to: number, dtSeconds: number, tau = 0.1): number {
  return from + (to - from) * (1 - Math.exp(-dtSeconds / tau));
}

const SETTLE_FRAMES = 20; // how many still frames in a row before the loop stops
const GIVE_UP_MS = 2000; // a label that never gets placed is ignored after this long
const SPARK_EVERY = 26; // one sparkle for every 26 px of travel
const SPARK_COLORS = ["#ffffff", "#ffd23f", "#ff8bd8", "#7df0ff"];

/** How far the arrow leans while it moves sideways at `speed` px per second: at most 22 degrees. */
export function lean(speed: number): number {
  return Math.max(-22, Math.min(22, speed / 35));
}

export interface Guide {
  /** The answer ended: fade out and stop. */
  fadeOut(): void;
  /** A new answer: forget the old target and hide. Labels already on screen don't attract the arrow. */
  reset(): void;
}

/** `stage` holds the renderer's output. `arrow` is the #guide element, already in the page. */
export function createGuide(stage: HTMLElement, arrow: HTMLElement): Guide {
  let seen = new WeakSet<Element>(); // anchors we have already glided to
  let target: Element | null = null;
  let x = 0;
  let y = 0;
  let placed = false; // has the arrow been given a start position yet?
  let frame = 0; // id of the pending animation frame, 0 = no loop running
  let lastTime = 0;
  let stillFrames = 0;
  let deadline = 0;
  let tilt = 0; // how far it leans now, in degrees
  let travelled = 0; // px since the last sparkle
  let sparks = 0; // sparkles so far, to take turns with the colours
  let arrived = true; // has it already bounced for this target?
  let off = false; // true from fadeOut() until reset(): the answer is over, ignore the renderer

  /** Where an element's centre is on screen. */
  const centreOf = (el: Element) => {
    const r = el.getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
  };

  /** Is the anchor visible, and already put in place by the renderer? (Before that it sits at the
   *  top-left corner, outside the figure.) */
  function isPlaced(anchor: Element, box: DOMRect): boolean {
    if (anchor.closest(".oui3-label")?.hasAttribute("hidden")) return false;
    const c = centreOf(anchor);
    return c.x > box.left + 20 && c.x < box.right && c.y > box.top + 20 && c.y < box.bottom;
  }

  /** Look for anchors we have not seen. The newest one (last in the page) becomes the target. */
  function pickNewTarget(box: DOMRect): boolean {
    let found = false;
    for (const anchor of stage.querySelectorAll(".oui3-label-dot")) {
      if (seen.has(anchor) || !isPlaced(anchor, box)) continue;
      seen.add(anchor);
      target = anchor;
      found = true;
    }
    return found;
  }

  function hasUnplacedAnchor(): boolean {
    for (const anchor of stage.querySelectorAll(".oui3-label-dot")) if (!seen.has(anchor)) return true;
    return false;
  }

  /** Leave one sparkle at the arrow. It removes itself when its animation ends. */
  function spark() {
    const star = document.createElement("i");
    star.className = "guide-spark";
    const spread = () => (Math.random() - 0.5) * 22;
    const style = { "--x": `${x + 14 + spread()}px`, "--y": `${y + 16 + spread()}px`, "--dx": `${spread()}px`, "--size": String(0.6 + Math.random() * 0.7), "--spark": SPARK_COLORS[sparks++ % SPARK_COLORS.length]! };
    for (const [name, value] of Object.entries(style)) star.style.setProperty(name, value);
    star.addEventListener("animationend", () => star.remove());
    document.body.append(star);
  }

  /** It reached its target: bounce once. Removing the class first lets the animation start again. */
  function arrive() {
    arrived = true;
    arrow.classList.remove("here");
    void arrow.offsetWidth; // makes the browser notice that the class was gone
    arrow.classList.add("here");
  }

  function tick(now: number) {
    frame = 0;
    const dt = Math.min(0.05, (now - lastTime) / 1000);
    lastTime = now;
    const box = stage.getBoundingClientRect();
    const reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false;

    const isNew = pickNewTarget(box);
    if (isNew) arrived = false;
    if (isNew && !placed) {
      // The very first target: start from the top-middle of the figure and glide down to it.
      x = box.left + box.width / 2;
      y = box.top + 40;
      placed = true;
      arrow.style.opacity = "1";
    }

    let moving = false;
    if (target?.isConnected && placed) {
      const goal = centreOf(target);
      const nx = reduced ? goal.x : approach(x, goal.x, dt);
      const ny = reduced ? goal.y : approach(y, goal.y, dt);
      const step = Math.hypot(nx - x, ny - y);
      travelled += step;
      if (travelled > SPARK_EVERY && !reduced && !arrived) {
        travelled = 0;
        spark();
      }
      // Lean into the movement, and straighten up slowly.
      tilt = reduced ? 0 : approach(tilt, dt > 0 ? lean((nx - x) / dt) : 0, dt, 0.07);
      arrow.style.setProperty("--lean", `${tilt.toFixed(1)}deg`);
      if (!arrived && Math.hypot(goal.x - nx, goal.y - ny) < 3) arrive();
      moving = Math.abs(tilt) > 0.2 || Math.abs(nx - x) > 0.25 || Math.abs(ny - y) > 0.25 || Math.abs(goal.x - nx) > 0.25 || Math.abs(goal.y - ny) > 0.25;
      x = nx;
      y = ny;
      arrow.style.transform = `translate(${x}px, ${y}px)`;
    }

    stillFrames = moving ? 0 : stillFrames + 1;
    // Keep going while moving, or while a label is still being placed (until the deadline).
    const waiting = hasUnplacedAnchor() && now < deadline;
    if (stillFrames < SETTLE_FRAMES || waiting) frame = requestAnimationFrame(tick);
  }

  /** Start the loop if it is not already running. */
  function wake() {
    if (off) return;
    deadline = performance.now() + GIVE_UP_MS;
    stillFrames = 0;
    if (frame) return;
    lastTime = performance.now();
    frame = requestAnimationFrame(tick);
  }

  // The renderer adds a label (and later un-hides it) inside `stage`: that is our cue.
  const watcher = new MutationObserver(wake);
  watcher.observe(stage, { childList: true, subtree: true, attributes: true, attributeFilter: ["hidden"] });
  window.addEventListener("resize", wake);

  function stop() {
    if (frame) cancelAnimationFrame(frame);
    frame = 0;
  }

  return {
    fadeOut() {
      off = true;
      stop();
      arrow.style.opacity = "0";
    },
    reset() {
      off = false;
      stop();
      // Labels of the old drawing may stay on screen. The arrow should only go to new ones.
      seen = new WeakSet(stage.querySelectorAll(".oui3-label-dot"));
      target = null;
      arrived = true;
      tilt = 0;
      arrow.classList.remove("here");
      placed = false;
      arrow.style.opacity = "0";
    },
  };
}
