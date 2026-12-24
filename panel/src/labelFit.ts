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

const GAP = 2; // keep this many pixels between a tag and the edge of the box

/** Start watching `stage` (the element the renderer draws into). */
export function keepLabelsInside(stage: HTMLElement): void {
  const fit = () => {
    for (const layer of stage.querySelectorAll(".oui3-figure-labels")) {
      const r = layer.getBoundingClientRect();
      const box = { left: r.left + GAP, top: r.top + GAP, right: r.right - GAP, bottom: r.bottom - GAP };
      for (const tag of layer.querySelectorAll<HTMLElement>(".oui3-label-tag")) {
        if (tag.closest(".oui3-label")?.hasAttribute("hidden")) continue;
        const t = tag.getBoundingClientRect();
        if (t.width === 0) continue;
        // Where the renderer put the tag, before any nudge from us: take our own margin back out,
        // so a tag the renderer later moves to a roomier spot is not left pushed aside.
        const mx = parseFloat(tag.style.marginLeft) || 0;
        const my = parseFloat(tag.style.marginTop) || 0;
        const natural = { left: t.left - mx, right: t.right - mx, top: t.top - my, bottom: t.bottom - my };
        const { dx, dy } = shiftInside(natural, box);
        if (Math.abs(dx - mx) < 0.5 && Math.abs(dy - my) < 0.5) continue; // already right: write nothing
        // Our margin is a style change too, so it wakes us once more; by then it matches and the chain ends.
        tag.style.marginLeft = `${dx}px`;
        tag.style.marginTop = `${dy}px`;
      }
    }
  };
  new MutationObserver(fit).observe(stage, {
    subtree: true,
    attributes: true,
    attributeFilter: ["style"],
    childList: true,
    characterData: true,
  });
}
