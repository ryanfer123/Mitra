/**
 * The abilities to do things on the Mac: type text for the user, and control apps and music.
 *
 * Where it fits: two of the abilities in index.ts. They only ask; actions/appActions.ts sends the
 * request, and the Mac app decides whether it runs, needs a click, or is refused.
 *
 *   "write a polite reply saying I'll be late" ──▶ type_text  ──▶ pasted where the cursor is
 *   "open Notion", "quit Docker"               ──▶ control_app ──▶ opened / a card asks first
 *   "play Kesariya on Spotify", "volume to 30" ──▶ control_app ──▶ Spotify, the Mac's volume
 */
import { z } from "zod";
import type { AppActions } from "../actions/appActions.ts";
import { WINDOW_SPOTS } from "../protocol.ts";
import type { WebSearch } from "../search/brave.ts";
import type { Ability, AbilityContext } from "./types.ts";

const typeInput = z.object({
  text: z.string().min(1).max(4000).describe("Only the text to type, exactly as it should appear. For selected text, the whole replacement"),
});

const controlInput = z.object({
  do: z.enum(["open_app", "quit_app", "open_site", "play_song", "music", "volume", "arrange_windows"]),
  name: z.string().trim().max(200).optional().describe("The app for open_app and quit_app, or the song and its artist for play_song"),
  url: z.string().trim().max(500).optional().describe("For open_site: a web address the user said, or one you found when the user asked you to open it"),
  command: z.enum(["play", "pause", "next", "previous", "what"]).optional().describe("For music"),
  percent: z.number().int().min(0).max(100).optional().describe("For volume"),
  windows: z
    .array(z.object({ app: z.string().trim().min(1).max(100), spot: z.enum(WINDOW_SPOTS) }))
    .max(4)
    .optional()
    .describe("For arrange_windows: each app and where its window goes"),
});

const TRACK = /open\.spotify\.com\/(?:intl-[a-z-]+\/)?track\/([A-Za-z0-9]{22})/;

/** The first Spotify track that a web search finds for these words. */
export async function findTrack(query: string, search: WebSearch, signal: AbortSignal): Promise<{ trackId: string; title: string } | undefined> {
  const found = await search.search({ query: `${query} site:open.spotify.com/track`, kind: "web", freshness: "any" }, signal);
  // Search often lists a cover or a karaoke version first. Take the track whose title holds the most
  // of the asked words (song and artist), and a cover only when one was asked for.
  const words = wordsOf(query);
  let best: { trackId: string; title: string; score: number } | undefined;
  for (const result of found) {
    const id = TRACK.exec(result.url)?.[1];
    if (!id) continue;
    const title = result.title.replace(/\s*\|\s*Spotify.*$/i, "").slice(0, 200);
    const have = new Set(wordsOf(title));
    let score = words.filter((w) => have.has(w)).length;
    if (NOT_ORIGINAL.test(title) && !NOT_ORIGINAL.test(query)) score -= 2;
    if (!best || score > best.score) best = { trackId: id, title, score };
  }
  return best && { trackId: best.trackId, title: best.title };
}

/** Versions people rarely mean when they name a song. */
const NOT_ORIGINAL = /\b(cover|karaoke|tribute|instrumental|sped up|slowed|nightcore|8d|made famous|in the style of)\b/i;

function wordsOf(text: string): string[] {
  return text.toLowerCase().replace(/[^\p{L}\p{N}\s]/gu, " ").split(/\s+/).filter((w) => w.length > 1 && !["by", "the", "song", "and", "lyrics", "on", "spotify"].includes(w));
}

export function controlAbilities(deps: { actions: AppActions; search: () => WebSearch }): Ability<any>[] {
  const typing: Ability<z.infer<typeof typeInput>> = {
    name: "type_text",
    description: "Type text where the user's cursor is, such as a reply in a chat or an email. It never presses Enter or Send.",
    input: typeInput,
    rules: `type_text: when the user asks you to write, reply, fill in or rewrite something and [From the app] says the cursor is in a text box. Write only the text itself, in the user's voice. If text is selected, give the whole replacement. Don't read it aloud: say one short sentence such as "Done, have a look." If there is no text box, the app shows it on a card with Copy.`,
    async run({ text }, { signal, turnId }) {
      return (await deps.actions.do(turnId, { kind: "type", text }, signal)).text;
    },
  };

  const control: Ability<z.infer<typeof controlInput>> = {
    name: "control_app",
    description: "Open or quit an app, arrange windows, open a website, play a song on Spotify, control the music, or set the volume.",
    input: controlInput,
    rules: `control_app: "open Notion" is open_app, "quit Docker" is quit_app (a card asks the user first), "open github.com" is open_site, "play Kesariya on Spotify" is play_song (name holds the song and its artist: add the best-known artist yourself when the user names only the song, such as "Kesariya Arijit Singh"), "next song", "what's playing" and "pause" are music (but "pause" is control_widgets while Mitra's own video is open), "volume to 30" is volume, "Chrome on the left and Notion on the right" is arrange_windows. Songs go to Spotify only when the user names Spotify; otherwise "play" a song or a video is find_videos and play_video. Say one short sentence.`,
    async run(input, { signal, turnId, question, widgets }) {
      const ask = (action: Parameters<AppActions["do"]>[1]) => deps.actions.do(turnId, action, signal).then((r) => r.text);
      switch (input.do) {
        case "open_app":
        case "quit_app":
          if (!input.name) return "Not done: say which app.";
          return ask({ kind: input.do === "open_app" ? "openApp" : "quitApp", name: input.name });
        case "open_site":
          if (!input.url) return "Not done: say which website.";
          // When the user said the site's name, the app opens any page on it without a card.
          return ask({ kind: "openSite", url: input.url, ...(siteNamedIn(input.url, question ?? "") ? { named: true as const } : {}) });
        case "play_song": {
          if (!input.name) return "Not done: say which song.";
          const track = await findTrack(input.name, deps.search(), signal).catch(() => undefined);
          if (!track) return "Not done: that song wasn't found on Spotify. Offer to play it on YouTube instead.";
          return ask({ kind: "playTrack", trackId: track.trackId, title: track.title });
        }
        case "music":
          if (input.command === "pause" && meansOurVideo(question ?? "", widgets)) {
            return `Not done: Mitra's own video is playing, so "pause" means that. Use control_widgets with target "video".`;
          }
          return ask({ kind: "music", command: input.command ?? "play" });
        case "arrange_windows":
          if (!input.windows?.length) return "Not done: say which app goes where.";
          return ask({ kind: "windows", moves: input.windows });
        case "volume":
          if (input.percent === undefined) return "Not done: say how loud, from 0 to 100.";
          return ask({ kind: "volume", percent: input.percent });
      }
    },
  };
  return [typing, control];
}

/**
 * "Pause" said while Mitra's own video plays is about that video, unless the user names a music app.
 * Decided here and not only in the rules above, because pausing Spotify instead looks like nothing
 * happened: the video simply goes on.
 *
 *   "pause"          + video playing  ──▶ true   (control_widgets)
 *   "pause Spotify"  + video playing  ──▶ false  (the music app)
 *   "pause"          + no video       ──▶ false
 */
function meansOurVideo(question: string, widgets: AbilityContext["widgets"]): boolean {
  if (/\b(spotify|apple music|music app|itunes)\b/i.test(question)) return false;
  return widgets?.some(({ id, state }) => id === "video" && state === "playing") ?? false;
}

/**
 * Did the user say this site's name this turn? "open jaibhasin.com slash blog" names jaibhasin.com.
 * Speech to text may write "jaibhasin dot com", so " dot " counts as a dot. Worked out here from the
 * user's own words, never from what the model says.
 */
export function siteNamedIn(url: string, question: string): boolean {
  let host: string;
  try {
    host = new URL(/^https?:\/\//i.test(url) ? url : `https://${url}`).hostname.toLowerCase().replace(/^www\./, "");
  } catch {
    return false;
  }
  if (!host.includes(".")) return false;
  const said = question.toLowerCase().replace(/\s+dot\s+/g, ".");
  const escaped = host.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  if (new RegExp(`(^|[^a-z0-9.-])(www\\.)?${escaped}($|[^a-z0-9-])`).test(said)) return true;
  // "open ui three js site dot vercel dot app": the same letters with the spaces and dashes left out.
  const squash = (text: string) => text.replace(/[\s-]+/g, "");
  return host.length >= 8 && squash(said).includes(squash(host));
}
