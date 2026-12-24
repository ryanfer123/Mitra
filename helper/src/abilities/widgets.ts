/**
 * The one ability that changes what Mitra has on the screen: close, move, resize, pause, resume.
 *
 * Where it fits: one of the abilities in index.ts. Drawings, the video and build cards are three
 * different windows in the Mac app, but the user calls them all "that widget", so the AI gets one tool
 * for all of them. The AI knows what is open from turn.screen (screen.ts writes it down):
 *
 *   Mitra's own widgets open now, by id: video "How to tie a knot" (playing, medium) at 20, 620, 320, 210.
 *
 *   "close it"             ──▶ {do: "close",  target: "video"}                   ─┐
 *   "put it on the right"  ──▶ {do: "move",   target: "video", spot: "right"}     ├─▶ app.do ──▶ the app's
 *   "make it bigger"       ──▶ {do: "resize", target: "video", size: "bigger"}    │              WidgetDesk
 *   "pause"                ──▶ {do: "pause",  target: "video"}                   ─┘
 *   "draw it again"        ──▶ no tool: the AI writes a new drawing, or calls play_video / watch_builds
 *
 * The app answers with what really happened, so the AI never says "done" about a widget that isn't there.
 */
import { z } from "zod";
import type { AppActions } from "../actions/appActions.ts";
import type { BuildWatcher } from "../builds/watcher.ts";
import { WIDGET_ACTIONS, WIDGET_RESIZES, WIDGET_SPOTS } from "../protocol.ts";
import type { Ability } from "./types.ts";

const input = z.object({
  do: z.enum(WIDGET_ACTIONS),
  target: z.string().trim().min(1).max(200).describe('An id from the open widgets, or "video", "drawing", "build" or "all"'),
  spot: z.enum(WIDGET_SPOTS).optional().describe("For move"),
  at: z
    .object({ x: z.number().min(0).max(1000), y: z.number().min(0).max(1000) })
    .optional()
    .describe('For move to a place in the snapshot ("put it here"), instead of spot'),
  size: z.enum(WIDGET_RESIZES).optional().describe("For resize"),
});

/** The same rule as widgetMatches in the app's WidgetControl.swift. */
export function widgetMatches(id: string, target: string): boolean {
  const [a, b] = [id.toLowerCase(), target.toLowerCase()];
  return b === "all" || a === b || a.startsWith(`${b}:`);
}

export function widgetsAbility({ actions, watcher }: { actions: AppActions; watcher?: BuildWatcher }): Ability<z.infer<typeof input>> {
  return {
    name: "control_widgets",
    description: "Close, move or resize Mitra's own widgets (drawings, the video, build cards), or pause and resume the video.",
    input,
    rules: `control_widgets: for "close that", "move it left", "make it bigger", "pause", "carry on". [From the app] lists the open widgets; one they circled or name wins, else the one you just made. "Stop watching my build" is close with target "build". The video is already held while you talk, so resume only if they ask. To redo a widget, write a new drawing, or call play_video or watch_builds again. Say one very short sentence.`,
    async run(change, { signal, turnId }) {
      if (change.do === "move" && !change.spot && !change.at) return "Not done: say where, with spot or at.";
      if (change.do === "resize" && !change.size) return "Not done: say which size.";
      signal.throwIfAborted(); // The user interrupted: nothing may change now.
      // A repository with no build yet is watched without a card, so the app can't know about it.
      const unwatched = change.do === "close" ? (watcher?.stopMatching((id) => widgetMatches(id, change.target)) ?? 0) : 0;
      const { status, text } = await actions.do(turnId, { kind: "widgets", ...change }, signal);
      return status === "not_found" && unwatched > 0 ? "Done. Stopped watching; no card was open." : text;
    },
  };
}
