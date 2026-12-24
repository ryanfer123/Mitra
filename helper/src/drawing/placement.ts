/**
 * Reads the AI's `place = Place(...)` line: where on the screen its widgets belong, and how big.
 *
 * Where it fits: turn.ts checks every drawing line here first. A Place line never reaches the panel,
 * because the renderer has no such component. It becomes a widget.place message, and the Mac app
 * puts the widget windows next to that spot instead of in a corner.
 *
 *   place = Place([620, 180, 240, 300], "large")  ──▶ { anchor: {x: 620, y: 180, width: 240, height: 300}, size: "large" }
 *   place = Place("small")                         ──▶ { size: "small" }
 *   place = Place("video", "small")                ──▶ { besideVideo: true, size: "small" }
 *   place = Place(btn, "large")                    ──▶ the box of `btn = Spot([...])`, written earlier this answer
 *
 * The box is in the snapshot's 0 to 1000 units, as in a Spot line: 0,0 is the top left.
 */
export type WidgetSize = "small" | "medium" | "large";

export interface Placement {
  anchor?: { x: number; y: number; width: number; height: number };
  /** Next to the video window, which the app knows and the snapshot may not show yet. */
  besideVideo?: true;
  size: WidgetSize;
}

const PLACE_LINE = /^\s*\$?\w+\s*=\s*Place\(([\s\S]*)\)\s*$/;
const BOX = /\[\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*\]/;
const SIZE = /"(small|medium|large)"/;

/** True for any Place line, also a broken one, so it is never sent to the renderer. */
export function isPlacement(code: string): boolean {
  return PLACE_LINE.test(code);
}

/** A name written first, as in Place(btn, "large"). */
const SPOT_NAME = /^\s*([A-Za-z_]\w*)\s*(?:,|$)/;

/**
 * The placement in a Place line, or undefined if the line says nothing usable. `spots` finds the
 * box of a Spot by its name, for Place(btn, ...). A name it doesn't know is read like any other word.
 */
export function readPlacement(code: string, spots?: (name: string) => Placement["anchor"]): Placement | undefined {
  const inside = PLACE_LINE.exec(code)?.[1];
  if (inside === undefined) return undefined;
  const size = (SIZE.exec(inside)?.[1] as WidgetSize | undefined) ?? "medium";
  if (/"video"/.test(inside)) return { besideVideo: true, size };
  const named = SPOT_NAME.exec(inside)?.[1];
  const spot = named === undefined ? undefined : spots?.(named);
  if (spot) return { anchor: { ...spot }, size };
  const box = BOX.exec(inside);
  if (!box) return SIZE.test(inside) ? { size } : undefined;
  const clamp = (n: number) => Math.min(1000, Math.max(0, n));
  const x = clamp(Number(box[1]));
  const y = clamp(Number(box[2]));
  const width = Math.min(clamp(Number(box[3])), 1000 - x);
  const height = Math.min(clamp(Number(box[4])), 1000 - y);
  if (![x, y, width, height].every(Number.isFinite)) return { size };
  // A box with no size is still a spot to stand next to, as long as it is a real point.
  return { anchor: { x, y, width, height }, size };
}
