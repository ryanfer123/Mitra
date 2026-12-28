/**
 * The abilities to find YouTube videos and to play one.
 *
 * Where it fits: two of the abilities in index.ts. the configured search service finds the videos, and the Mac app
 * plays them in its own window. Here we only tell the app which one.
 *
 *   "play a video about knots"  ──▶ find_videos ──▶ numbers 4, 5, 6 ──▶ play_video(4) ──▶ video.play
 *   "find videos about knots"   ──▶ find_videos ──▶ cards Show(4), Show(5) … a click plays one too
 *
 * Pausing, moving and closing it is control_widgets (widgets.ts), like for every other widget.
 */
import { z } from "zod";
import type { HelperMessage } from "../protocol.ts";
import type { WebSearch } from "../search/brave.ts";
import type { Ability } from "./types.ts";

const MOST = 6;

export interface VideoDeps {
  search: () => WebSearch;
  /** Sends a message to the Mac app. */
  send(message: HelperMessage): void;
}

const find = z.object({
  query: z.string().trim().min(1).max(200).describe("Short search words for YouTube"),
});
const play = z.object({ number: z.number().int().positive().describe("The number of a video that was found") });

/** The 11 characters that name the video in its address. */
const idOf = (url: string) => /[?&]v=([A-Za-z0-9_-]{11})(?:&|$)/.exec(url)?.[1];

export function videoAbilities({ search, send }: VideoDeps): Ability<any>[] {
  const finder: Ability<z.infer<typeof find>> = {
    name: "find_videos",
    description: "Find YouTube videos.",
    input: find,
    rules: `find_videos: use it when the user wants to watch something. If they say "play", call play_video straight after it with the best match, and don't show cards. If they ask to find or see videos, show 2 to 4 of them with Show, and don't play any.`,
    async run({ query }, { signal, results }) {
      const found = await search().search({ query, kind: "video", freshness: "any" }, signal);
      if (found.length === 0) return "No videos were found.";
      return results.forModel(results.add(found.slice(0, MOST).map((video) => ({ kind: "video" as const, ...video }))));
    },
  };

  const player: Ability<z.infer<typeof play>> = {
    name: "play_video",
    description: "Play one of the videos that were found, in a window on the user's Mac.",
    input: play,
    rules: `play_video: needs the number of a video you found. It starts when you stop speaking, so say only one very short sentence.`,
    async run({ number }, { signal, turnId, results }) {
      const item = results.get(number);
      const videoId = item?.kind === "video" ? idOf(item.url) : undefined;
      if (item?.kind !== "video" || !videoId) return "Not done: that number is not a video. Use find_videos first.";
      signal.throwIfAborted(); // The user interrupted: nothing may start now.
      send({ type: "video.play", turnId, videoId, title: item.title.slice(0, 200) });
      return "It starts as soon as you stop speaking.";
    },
  };
  return [finder, player];
}
