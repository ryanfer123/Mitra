// anchors.ts: where each named part of the drawing sits, so Mitra's pen can point at it.
// Fits in: every statement the AI writes has a name (`day1 = Day(...)`, `map = Map(...)`). Each part
// the page draws as HTML is tagged with the name of its statement, and a Day's stops with
// `day1.1`, `day1.2` ... The page tells the Mac app where those parts are, in the page's own points
// from its top left, whenever they move. The app turns them into places on the screen, and the pen
// draws lines, notes and circles between them. Only names and boxes leave the page, never words.

import type { Library } from "../vendor/threejs-lang.mjs";

/** The names the helper accepts as anchors: a statement name, maybe with a stop number. */
const NAME = /^[A-Za-z_][A-Za-z0-9_]{0,39}(\.[0-9]{1,2})?$/;
/** Enough for any answer; a page with more is not one the pen can point into sensibly. */
const MOST = 80;

export type Box = [number, number, number, number];

interface ElementContext {
  element?: { statementId?: unknown };
}
interface HtmlComponent {
  kind: string;
  create(ctx: ElementContext, props: unknown): unknown;
  update?(inst: unknown, props: unknown, ctx: ElementContext, prev: unknown): void;
  node?(inst: unknown): unknown;
}

function tag(comp: HtmlComponent, inst: unknown, ctx: ElementContext | undefined): void {
  const id = ctx?.element?.statementId;
  if (typeof id !== "string" || !NAME.test(id)) return;
  const node = comp.node ? comp.node(inst) : inst;
  if (node instanceof Element && node.getAttribute("data-anchor") !== id) node.setAttribute("data-anchor", id);
}

/**
 * Tag every HTML part with the name of the statement that made it. Parts written inline inside
 * another statement (`Card("Hi", [Text("x")])`) carry the same name; the outermost one counts.
 * 3D parts have no box on the page and are left out.
 */
export function tagAnchors(library: Library): void {
  const components = (library as unknown as { components: Record<string, { component: HtmlComponent }> }).components;
  for (const def of Object.values(components)) {
    const comp = def?.component;
    if (!comp || comp.kind !== "html" || (comp as { anchorTagged?: boolean }).anchorTagged) continue;
    const create = comp.create.bind(comp);
    const update = comp.update?.bind(comp);
    comp.create = (ctx, props) => {
      const inst = create(ctx, props);
      tag(comp, inst, ctx);
      return inst;
    };
    if (update) {
      comp.update = (inst, props, ctx, prev) => {
        update(inst, props, ctx, prev);
        tag(comp, inst, ctx);
      };
    }
    (comp as { anchorTagged?: boolean }).anchorTagged = true;
  }
}

/** The name a part inside `ctx`'s statement goes by, such as a Day's second stop: `day1.2`. */
export function partName(ctx: unknown, part: number): string | null {
  const id = (ctx as ElementContext | undefined)?.element?.statementId;
  const name = `${String(id)}.${part}`;
  return typeof id === "string" && NAME.test(name) ? name : null;
}

/** Where each named part is now, cut to what can be seen. Parts out of sight are left out. */
export function readAnchors(stage: HTMLElement): Record<string, Box> {
  const out: Record<string, Box> = {};
  const width = window.innerWidth || stage.clientWidth;
  const height = window.innerHeight || stage.clientHeight;
  let count = 0;
  for (const el of stage.querySelectorAll<HTMLElement>("[data-anchor]")) {
    const name = el.getAttribute("data-anchor") ?? "";
    if (!NAME.test(name) || name in out) continue;
    const r = el.getBoundingClientRect();
    const x = Math.max(0, r.left);
    const y = Math.max(0, r.top);
    const w = Math.min(width, r.right) - x;
    const h = Math.min(height, r.bottom) - y;
    if (!(w >= 1 && h >= 1)) continue;
    out[name] = [Math.round(x), Math.round(y), Math.round(w), Math.round(h)];
    if (++count >= MOST) break;
  }
  return out;
}

/**
 * Tell the app where the parts are whenever that changes. Anything that can move a part wakes the
 * watch: a drawing or a photo arriving, a card sliding in, a scroll or a resize. It then looks a few
 * times a second until nothing has moved for `settle` milliseconds, and sleeps again, so a page that
 * just sits there costs nothing. Returns a function that stops watching.
 */
export function watchAnchors(
  stage: HTMLElement, post: (anchors: Record<string, Box>) => void, every = 250, settle = 2000,
): () => void {
  let last = "";
  let timer: ReturnType<typeof setInterval> | undefined;
  let quietSince = 0;
  const check = () => {
    const anchors = stage.querySelector("[data-anchor]") ? readAnchors(stage) : {};
    const key = JSON.stringify(anchors);
    if (key !== last) {
      last = key;
      quietSince = Date.now();
      post(anchors);
    } else if (Date.now() - quietSince >= settle && timer !== undefined) {
      clearInterval(timer);
      timer = undefined;
    }
  };
  const wake = () => {
    quietSince = Date.now();
    if (timer === undefined) timer = setInterval(check, every);
  };
  const watched = ["scroll", "load", "transitionend", "animationend"] as const;
  for (const name of watched) document.addEventListener(name, wake, { capture: true, passive: true });
  window.addEventListener("resize", wake);
  const changes = typeof MutationObserver === "undefined" ? undefined : new MutationObserver(wake);
  changes?.observe(stage, { childList: true, subtree: true, attributes: true });
  return () => {
    if (timer !== undefined) clearInterval(timer);
    changes?.disconnect();
    for (const name of watched) document.removeEventListener(name, wake, { capture: true });
    window.removeEventListener("resize", wake);
  };
}
