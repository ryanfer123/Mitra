// labelFit.ts: keeps every label tag fully inside the figure, so none is ever cut off.
// Fits in: src/main.ts starts it once for the page. The renderer puts each tag a fixed distance
// from the model. When the model is close to the panel's edge, a 104 px wide tag does not fit in
// the room left, and the figure's box clips it. We nudge such a tag back in using its CSS margin
// (a property the renderer never touches), so the leader line still points at it.
//
// How it stays cheap: a MutationObserver wakes us only when the renderer has just moved a label
// (it rewrites the tag's style then). Nothing runs while the picture is still.

interface Box {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

/** How far to move along one axis so [lo, hi] lies inside [boxLo, boxHi]. */
function pull(lo: number, hi: number, boxLo: number, boxHi: number): number {
  let d = 0;
  if (hi > boxHi) d = boxHi - hi; // sticks out at the far end: pull back
  if (lo + d < boxLo) d = boxLo - lo; // sticks out at the near end: push in (this wins if it is too big)
  return d;
}

/** How far (dx, dy) to move `tag` so it lies inside `box`. If it is too big, its top-left fits. */
export function shiftInside(tag: Box, box: Box): { dx: number; dy: number } {
  return { dx: pull(tag.left, tag.right, box.left, box.right), dy: pull(tag.top, tag.bottom, box.top, box.bottom) };
}

const GAP = 5;

/** The vendor spaces tags by a fixed line height. Fit the actual text, including wrapped
 * translations. Choose the nearest gap in this column without shifting unrelated labels. */
export function placeTag(tag: Box, box: Box, occupied: Box[]): Box {
  const { dx, dy } = shiftInside(tag, box);
  const left = tag.left + dx, right = tag.right + dx;
  const height = tag.bottom - tag.top;
  const preferred = tag.top + dy;
  const blocked = occupied.filter(r => left < r.right + GAP && right > r.left - GAP);
  const fits = (top: number) => top >= box.top && top + height <= box.bottom &&
    blocked.every(r => top + height + GAP <= r.top || top >= r.bottom + GAP);
  let top = preferred;
  if (!fits(top)) {
    const choices = blocked.flatMap(r => [r.top - height - GAP, r.bottom + GAP]);
    top = choices.filter(fits).sort((a,b) => Math.abs(a-preferred) - Math.abs(b-preferred))[0] ?? top;
  }
  return { left, right, top, bottom: top + height };
}

/** Keep the line's origin pinned to the model, and its end on the shifted callout.
 * The renderer rewrites the endpoints on every rotation. SVG attributes don't trigger
 * our observer, so changing the line cannot schedule another fitting pass. */
function connect(tag: HTMLElement, dx: number, dy: number): void {
  const line = tag.parentElement?.querySelector("line");
  if (!line) return;
  const grow = Number(tag.style.opacity || 1);
  for (const [attr, point] of [["x2", parseFloat(tag.style.left) + dx], ["y2", parseFloat(tag.style.top) + dy]] as const) {
    if (!Number.isFinite(point)) continue;
    const value = (point * grow).toFixed(1);
    if (line.getAttribute(attr) !== value) line.setAttribute(attr, value);
  }
}

export function keepLabelsInside(stage: HTMLElement): void {
  const fit = () => {
    for (const layer of stage.querySelectorAll(".oui3-figure-labels")) {
      const r = layer.getBoundingClientRect();
      const box = { left: r.left + GAP, top: r.top + GAP, right: r.right - GAP, bottom: r.bottom - GAP };
      const occupied: Box[] = [];
      const zoom = layer.closest(".oui3-figure")?.querySelector(".fv-zoom")?.getBoundingClientRect();
      if (zoom?.width) occupied.push(zoom);
      // Read all measurements before writing margins. This prevents a forced layout per label.
      const edits = [];
      for (const tag of layer.querySelectorAll<HTMLElement>(".oui3-label-tag")) {
        if (tag.closest(".oui3-label")?.hasAttribute("hidden")) continue;
        const t = tag.getBoundingClientRect();
        if (!t.width) continue;
        const mx = parseFloat(tag.style.marginLeft) || 0;
        const my = parseFloat(tag.style.marginTop) || 0;
        const natural = { left: t.left - mx, right: t.right - mx, top: t.top - my, bottom: t.bottom - my };
        // On compact windows the tag can be pushed back over its own endpoint,
        // hiding the very part it identifies. Allow room for the dot as well.
        const dot = tag.parentElement?.querySelector(".oui3-label-dot")?.getBoundingClientRect();
        const placed = placeTag(natural, box, dot?.width ? [...occupied, dot] : occupied);
        occupied.push(placed);
        edits.push({ tag, mx, my, dx: placed.left - natural.left, dy: placed.top - natural.top });
      }
      for (const { tag, dx, dy, mx, my } of edits) {
        if (Math.abs(dx - mx) >= 0.5) tag.style.marginLeft = dx + "px";
        if (Math.abs(dy - my) >= 0.5) tag.style.marginTop = dy + "px";
        if (dx || dy || mx || my) connect(tag, dx, dy);
      }
    }
  };
  const observer = new MutationObserver(() => {
    fit();
    // Our own margin writes are synchronous. Ignore them, so even a subpixel
    // rounding difference at a collision boundary can never re-enter this pass.
    observer.takeRecords();
  });
  observer.observe(stage, {
    subtree: true, attributes: true, attributeFilter: ["style", "hidden"], childList: true, characterData: true,
  });
}
