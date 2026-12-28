/**
 * The messages the Mac app and this helper send each other.
 *
 *   Mac app  ── AppMessage ──▶  helper      "the user started talking", "here is some audio"
 *   Mac app  ◀── HelperMessage ──  helper   "play this sound", "the answer is finished"
 *
 * Each message is one line of JSON. One question and its answer is a "turn", and every message
 * about it carries the same turnId, so late messages from an old turn can be recognised.
 *
 * The Swift twin of this file is app/Sources/MitraCore/Messages.swift. Both are tested against
 * protocol/examples.json, so change all three together.
 */
import { z } from "zod";

const turnId = z.string().min(1);
/** Sound as text: 16-bit mono samples in base64. JSON cannot hold raw bytes. */
const pcm = z.base64();
const line = z.number().int().nonnegative();
/** Things the agent finds (news, places…) are numbered, and their cards are known by that number. */
const number = z.number().int().positive();

/** API keys the user typed in Settings. A missing one may still come from the .env file. */
export const ApiKeys = z.object({
  sarvam: z.string().optional(),
  fish: z.string().optional(),
  openai: z.string().optional(),
  anthropic: z.string().optional(),
  /** Brave Search, for news and anything recent. Everything else works without it. */
  brave: z.string().optional(),
});
export type ApiKeys = z.infer<typeof ApiKeys>;

/** One of the services that need a key. The names are the ones in ApiKeys. */
const keyService = z.enum(["sarvam", "fish", "openai", "anthropic", "brave"]);
export type KeyService = z.infer<typeof keyService>;
/** See settings/keyCheck.ts. */
const keyResult = z.enum(["works", "refused", "unsure", "missing"]);
export type KeyResult = z.infer<typeof keyResult>;

/** Where a window can go on its screen. */
export const WINDOW_SPOTS = ["left", "right", "top", "bottom", "full", "center", "topLeft", "topRight", "bottomLeft", "bottomRight", "minimize"] as const;
/** A local date, or a local date and time, such as "2026-12-20" or "2026-12-20T18:00". */
const localTime = z.string().regex(/^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2})?$/);

/** What a robot's row in the dock can offer. The helper decides which, the app only shows them. */
export const JOB_BUTTONS = ["stop", "retry", "merge", "view", "open", "reveal", "undo", "dismiss"] as const;
export type JobButton = (typeof JOB_BUTTONS)[number];

/** A box on the captured display, in 0 to 1000 units of the snapshot, 0,0 at the top left. */
const box = z.object({
  x: z.number().min(0).max(1000),
  y: z.number().min(0).max(1000),
  width: z.number().min(0).max(1000),
  height: z.number().min(0).max(1000),
});

/** Where one of Mitra's own widgets can go. It keeps its size there. */
export const WIDGET_SPOTS = ["left", "right", "top", "bottom", "center", "topLeft", "topRight", "bottomLeft", "bottomRight"] as const;
/** What can be done with a widget. pause and resume are for the video. */
export const WIDGET_ACTIONS = ["close", "move", "resize", "pause", "resume"] as const;
/** A size by name, or one step from the present one. */
export const WIDGET_RESIZES = ["small", "medium", "large", "bigger", "smaller"] as const;

/** How big a widget is. The app turns it into points for the screen in use. */
const widgetSize = z.enum(["small", "medium", "large"]);

/** What the pen can point at: a block or card of the answer (`day1`), a Day's stop (`day1.2`), or a Spot. */
export const ANCHOR_NAME = /^[A-Za-z_][A-Za-z0-9_]{0,39}(\.[0-9]{1,2})?$/;
const anchor = z.string().regex(ANCHOR_NAME);
const anchors = z.array(anchor).min(1).max(6);
const penWords = z.string().min(1).max(60);
export const PEN_STYLES = ["pen", "dotted", "subtle"] as const;

/** One canvas line of the answer, as docs/canvas.md describes it. `id` is the line's own name. */
const canvasItem = z.discriminatedUnion("kind", [
  z.object({ kind: z.literal("spot"), id: anchor, box }),
  z.object({ kind: z.literal("connect"), id: anchor, from: anchor, to: anchor, style: z.enum(PEN_STYLES), note: penWords.optional() }),
  z.object({ kind: z.literal("callout"), id: anchor, at: anchor, text: penWords }),
  z.object({ kind: z.literal("spotlight"), id: anchor, at: anchor }),
  z.object({ kind: z.literal("circle"), id: anchor, around: anchors }),
  z.object({ kind: z.literal("keep"), id: anchor, around: anchors }),
  z.object({ kind: z.literal("order"), id: anchor, around: z.array(anchor).min(2).max(9) }),
]);
export type CanvasItem = z.infer<typeof canvasItem>;

/** One walkthrough: the steps of one how-to, from its first circle to "done". */
const walkId = z.string().min(1).max(60);
/** What the user did after a step was circled. Several can come together, such as a click that opens a menu. */
export const WALK_HAPPENINGS = ["clicked_target", "clicked_elsewhere", "typed", "scrolled", "menu", "window", "page", "app"] as const;
export type WalkHappening = (typeof WALK_HAPPENINGS)[number];
/**
 * What a walkthrough step waits for. The scroll ones are for when the next button isn't on the screen
 * yet: the mark is then the page or list to scroll, and the app draws an arrow on it, not a circle.
 */
export const WALK_WAITS = ["click", "type", "scroll_down", "scroll_up"] as const;
export type WalkWait = (typeof WALK_WAITS)[number];
/** One red pen mark of a walkthrough, in 0..1000 coordinates of the captured display, 0,0 top-left. */
const walkMark = box.extend({
  style: z.enum(["ring", "circle", "arrow"]),
  label: z.string().max(60).optional(),
});

export const AppMessage = z.discriminatedUnion("type", [
  z.object({
    type: z.literal("configure"),
    keys: ApiKeys,
    searchAgent: z.string().regex(/^[A-Za-z0-9_-]{1,128}$/).optional(),
    model: z.string(),
    voiceId: z.string(),
    /** The Mac's region, such as "IN", so "the news" means news from there. */
    region: z.string().regex(/^[A-Z]{2}$/).optional(),
    /** Where the user lives, if they typed it in Settings. Used for "what's the weather?". */
    city: z.string().max(100).optional(),
    /** Whether Mitra learns about the user on its own after conversations. Left out: yes. */
    learn: z.boolean().optional(),
    /** Whether spoken answers use the model's fast mode, at twice the price. Left out: normal speed. */
    fast: z.boolean().optional(),
  }),
  /** jobId: these words answer that robot's question. They go to the robot, not to the main agent. */
  z.object({ type: z.literal("turn.start"), turnId, jobId: z.string().max(60).optional() }),
  /** About 100 ms of microphone sound at 16 kHz. */
  z.object({ type: z.literal("turn.audio"), turnId, pcm }),
  z.object({ type: z.literal("turn.end"), turnId, focus: anchor.optional() }),
  /** The user clicked an answer to Mitra's question, or typed one. A whole turn without a microphone. */
  z.object({ type: z.literal("turn.text"), turnId, focus: anchor.optional(), text: z.string().min(1).max(1000) }),
  /**
   * The user clicked a card and its work is over (app.outcome came just before). A whole turn without
   * a microphone: say what came of it. turn.empty if a question has told the AI about it already.
   */
  z.object({ type: z.literal("turn.card"), turnId }),
  /** The Clear button in the notch: delete the saved conversation. */
  z.object({ type: z.literal("history.local"), id: z.string(), turnId: z.string(), summary: z.string(), text: z.string() }),
  z.object({ type: z.literal("history.clear") }),
  /** The New session button in the notch: drop active context while keeping memory files and Recent list. */
  z.object({ type: z.literal("session.reset") }),
  /** What was on screen while the user spoke. Sent once, a moment after turn.end. */
  z.object({
    type: z.literal("turn.screen"),
    turnId,
    /** Why there are or aren't images: the user can switch this off, and macOS can refuse it. */
    status: z.enum(["shown", "off", "not_allowed", "failed"]),
    /** The app in front. Left out when the user has hidden that app from us. */
    app: z.string().max(100).optional(),
    /** In the order they were taken. markedAt: seconds into speaking, only if the user drew on it. */
    images: z
      .array(z.object({ jpeg: z.base64(), markedAt: z.number().nonnegative().optional() }))
      .max(5),
    /**
     * The text box the cursor was in when the keys went down. ready: type_text can type there.
     * selected: the user's selected text, never from a password field or a hidden app.
     */
    textBox: z
      .object({ state: z.enum(["none", "password", "ready"]), selected: z.string().max(4000).optional() })
      .optional(),
    /**
     * The windows visible on the captured display, front-most first. front: the one the user works
     * in. Apps under Never show these apps are left out. App names only, never window titles.
     */
    windows: z
      .array(z.object({ app: z.string().max(60), box, front: z.literal(true).optional() }))
      .max(12)
      .optional(),
    /**
     * Mitra's own windows that are open: "video", "drawing:1" … and "build:owner/name". Sent whatever
     * `status` is, because Mitra put them there itself. Left out when nothing is open.
     */
    widgets: z
      .array(
        z.object({
          id: z.string().min(1).max(200),
          title: z.string().max(120).optional(),
          /** "playing" or "paused" for the video, "running", "passed" … for a build. */
          state: z.string().max(20).optional(),
          size: widgetSize,
          /** Left out when it is on another display than the snapshot. */
          box: box.optional(),
        }),
      )
      .max(12)
      .optional(),
  }),
  /** linesPlayed: how many spoken lines the user heard, so we remember only those. */
  z.object({ type: z.literal("turn.cancel"), turnId, linesPlayed: line }),
  /** The answer to places.find: places, or the reason why there are none. Never any coordinates. */
  z.object({
    type: z.literal("places.found"),
    id: z.string(),
    /** The area that was searched. Left out when it was around the user. */
    from: z.string().max(200).optional(),
    places: z
      .array(
        z.object({
          /** The app's own name for this place, to ask for a map of it later. */
          placeId: z.string(),
          queryIndex: z.number().int().min(0).max(7).optional(),
          title: z.string().max(200),
          address: z.string().max(300),
          /** Left out in a big area such as a city, where a distance from the middle means nothing. */
          metres: z.number().nonnegative().optional(),
          walkMinutes: z.number().nonnegative().optional(),
          carMinutes: z.number().nonnegative().optional(),
        }),
      )
      .max(8)
      .optional(),
    /** asking: macOS is asking the user for permission to use the location right now. */
    error: z.enum(["asking", "not_allowed", "not_found", "failed"]).optional(),
  }),
  /** Settings > Accounts > Gmail > Disconnect: sign out of Google and revoke Mitra's access there. */
  z.object({ type: z.literal("google.disconnect") }),
  /** Settings: does this key work? Without `key`, the one in use now, which may come from .env. */
  z.object({ type: z.literal("key.check"), id: z.string().max(60), service: keyService, key: z.string().max(500).optional() }),
  /** Settings: say one short sentence in this voice. A new one stops the one before. */
  z.object({ type: z.literal("voice.try"), id: z.string().max(60), voiceId: z.string().max(100) }),
  /**
   * A widget is gone from the screen, whoever closed it. "build:owner/name": stop updating that build
   * card. "drawing": the last window of the drawing closed, so the AI should no longer talk about it.
   */
  z.object({ type: z.literal("widget.closed"), id: z.string().max(200) }),
  /** The user pressed a button on a robot in the dock. The helper checks that it is really offered. */
  z.object({ type: z.literal("job.do"), id: z.string().max(60), button: z.enum(JOB_BUTTONS) }),
  /** The user answered a robot's question, by a click or by typing. */
  z.object({ type: z.literal("job.answer"), id: z.string().max(60), text: z.string().min(1).max(1000) }),
  /** The app's answer to app.do with the same id. */
  z.object({
    type: z.literal("app.did"),
    id: z.string(),
    status: z.enum(["done", "waiting", "refused", "not_allowed", "not_found", "failed"]),
    text: z.string().max(4000).optional(),
  }),
  /**
   * The user did something after a walkthrough step was circled, and the screen has settled. This
   * starts a new turn (turnId) with no sound: the helper decides the next step. It may ask for a
   * picture with walk.look first. front: the window in front, to tell whether a remembered step fits.
   */
  z.object({
    type: z.literal("walk.next"),
    turnId,
    walkId,
    step: z.number().int().positive(),
    happened: z.array(z.enum(WALK_HAPPENINGS)).min(1).max(WALK_HAPPENINGS.length),
    /** Where a click that missed the circle landed, on the same display as the circle. */
    at: z.object({ x: z.number().min(0).max(1000), y: z.number().min(0).max(1000) }).optional(),
    front: z
      .object({
        /** Left out when the user hid that app from Mitra. */
        app: z.string().max(100).optional(),
        /** The front window's title, only to match remembered steps. Never shown to the model. */
        title: z.string().max(200).optional(),
        /** The front window in points, top-left of the main display. */
        frame: z
          .object({ x: z.number(), y: z.number(), width: z.number().nonnegative(), height: z.number().nonnegative() })
          .optional(),
      })
      .optional(),
  }),
  /** The user ended the walkthrough: Esc, the Stop pill, or a minute with nothing done. */
  z.object({ type: z.literal("walk.stop"), walkId, why: z.enum(["esc", "button", "idle"]) }),
  /** What became of a card that waited for the user's click. text: what a script or command printed. */
  z.object({
    type: z.literal("app.outcome"),
    summary: z.string().max(200),
    status: z.enum(["done", "cancelled", "expired", "failed"]),
    text: z.string().max(4000).optional(),
  }),
]);
export type AppMessage = z.infer<typeof AppMessage>;

export const HelperMessage = z.discriminatedUnion("type", [
  z.object({ type: z.literal("ready") }),
  /** The answer to key.check with the same id. */
  z.object({ type: z.literal("key.checked"), id: z.string(), result: keyResult }),
  /** The sound for voice.try with the same id, at 24 kHz, in pieces. */
  z.object({ type: z.literal("voice.sample"), id: z.string(), pcm }),
  /** No more sound. message: what went wrong, if it didn't work. */
  z.object({ type: z.literal("voice.sampleEnd"), id: z.string(), message: z.string().optional() }),
  z.object({ type: z.literal("turn.voiceGuide"), turnId }),
  z.object({ type: z.literal("turn.localTool"), turnId, text: z.string().max(120) }),
  z.object({ type: z.literal("turn.localScreen"), turnId, text: z.string().max(120) }),
  z.object({ type: z.literal("turn.caption"), turnId, text: z.string() }),
  z.object({ type: z.literal("turn.transcribed"), turnId }),
  /** A piece of one spoken line at 24 kHz. A line usually arrives in many pieces. */
  z.object({ type: z.literal("turn.speech"), turnId, line, pcm, text: z.string().max(4000).optional() }),
  /** No more sound for this line. text: its words, for the captions when the answer is saved as a clip. */
  z.object({ type: z.literal("turn.speechEnd"), turnId, line, text: z.string().max(4000).optional() }),
  /** One statement of the 3D drawing, such as a part or a label. It appears while `line` is spoken. */
  z.object({ type: z.literal("turn.drawing"), turnId, line, code: z.string().min(1).max(4000) }),
  /** Where card `number` leads. The app opens it only when the user clicks that card. */
  z.object({
    type: z.literal("turn.source"),
    turnId,
    number,
    url: z.url({ protocol: /^https?$/ }).max(2000),
  }),
  /** The picture for card `number`, as base64. It may come long after the card, or never. */
  z.object({
    type: z.literal("turn.photo"),
    turnId,
    number,
    mime: z.enum(["image/jpeg", "image/png", "image/webp"]),
    data: z.base64(),
  }),
  /** Draw a map of these places, with pins numbered in this order. It becomes the photo of card `number`. */
  z.object({
    type: z.literal("turn.map"),
    turnId,
    number,
    placeIds: z.array(z.string()).min(1).max(8),
  }),
  /**
   * Find places with Apple's maps. One query gives up to 5 places, and several give the best match of
   * each. Without `near`, search around the user. The app answers with places.found.
   */
  z.object({
    type: z.literal("places.find"),
    id: z.string(),
    queries: z.array(z.string()).min(1).max(8),
    near: z.string().optional(),
  }),
  /** Nobody waits for this answer any more. */
  z.object({ type: z.literal("places.cancel"), id: z.string() }),
  /** Play this YouTube video in its own window. It starts when the answer has been spoken. */
  z.object({
    type: z.literal("video.play"),
    turnId,
    videoId: z.string().regex(/^[A-Za-z0-9_-]{11}$/),
    title: z.string().max(200),
  }),
  /**
   * One pen stroke on the see-through layer over the whole screen, or a Spot on the user's screen
   * that later strokes can point at. It appears while `line` is spoken. See docs/canvas.md.
   */
  z.object({ type: z.literal("canvas.draw"), turnId, line, item: canvasItem }),
  /**
   * The next step of a walkthrough: circle these marks, show "Step n" on the notch, and watch what the
   * user does. waitFor "type": a click into the circled box alone isn't the step, typing is.
   * words: what is written on the thing to click. The app finds them on the screen and circles them there.
   * waitFor "scroll_down" or "scroll_up": an arrow on the marked area, and the step is scrolling.
   */
  z.object({
    type: z.literal("walk.step"),
    turnId,
    walkId,
    step: z.number().int().positive(),
    goal: z.string().min(1).max(80),
    marks: z.array(walkMark).min(1).max(3),
    waitFor: z.enum(WALK_WAITS),
    words: z.string().min(1).max(80).optional(),
  }),
  /** Take one picture of the display the walkthrough is on and send it as turn.screen for this turn. */
  z.object({ type: z.literal("walk.look"), turnId, walkId }),
  /** The walkthrough is over. done: the goal was reached. stopped: the user moved on or asked to stop. */
  z.object({ type: z.literal("walk.end"), walkId, reason: z.enum(["done", "stopped"]) }),
  /**
   * Where this answer's widgets go: next to `anchor` (0..1000 top-left coords of the snapshot), and
   * how big. Without an anchor, the app keeps its usual corners and only changes the size.
   */
  z.object({
    type: z.literal("widget.place"),
    turnId,
    anchor: box.optional(),
    /** Next to the video window instead of a spot on the snapshot. */
    besideVideo: z.literal(true).optional(),
    size: widgetSize,
  }),
  /**
   * A live widget, such as a GitHub build. The same id updates the same card. It belongs to no turn:
   * it keeps changing while the user does other things, until they close it.
   */
  z.object({
    type: z.literal("widget.update"),
    id: z.string().max(200),
    title: z.string().max(120),
    subtitle: z.string().max(200).optional(),
    state: z.enum(["waiting", "running", "passed", "failed", "stopped"]),
    rows: z
      .array(
        z.object({
          label: z.string().max(120),
          state: z.enum(["waiting", "running", "passed", "failed", "stopped"]),
          detail: z.string().max(40).optional(),
        }),
      )
      .max(6),
    url: z.string().max(500).optional(),
    /** When the build began and ended, as ISO dates, so the card can count the time itself. */
    startedAt: z.string().max(40).optional(),
    finishedAt: z.string().max(40).optional(),
    updatedAt: z.string().max(40),
  }),
  /**
   * Do something on the Mac. The app decides whether it runs at once, waits for the user's click on a
   * card, or is refused. The helper never says whether an action is safe.
   */
  z.object({
    type: z.literal("app.do"),
    id: z.string(),
    turnId,
    action: z.discriminatedUnion("kind", [
      z.object({ kind: z.literal("type"), text: z.string().min(1).max(4000) }),
      z.object({ kind: z.literal("openApp"), name: z.string().min(1).max(100) }),
      z.object({ kind: z.literal("quitApp"), name: z.string().min(1).max(100) }),
      /** named: the user said this site's name this turn (worked out by the helper, never by the model). */
      z.object({ kind: z.literal("openSite"), url: z.string().min(1).max(500), named: z.literal(true).optional() }),
      z.object({ kind: z.literal("playTrack"), trackId: z.string().regex(/^[A-Za-z0-9]{22}$/), title: z.string().max(200) }),
      z.object({ kind: z.literal("music"), command: z.enum(["play", "pause", "next", "previous", "what"]) }),
      z.object({ kind: z.literal("volume"), percent: z.number().int().min(0).max(100) }),
      /** Put windows in place, such as Chrome on the left and Notion on the right. */
      z.object({
        kind: z.literal("windows"),
        moves: z.array(z.object({ app: z.string().min(1).max(100), spot: z.enum(WINDOW_SPOTS) })).min(1).max(4),
      }),
      /**
       * Change Mitra's own widgets. target: an id from turn.screen's widgets, a kind ("video",
       * "drawing", "build") or "all". move needs a spot, or a point in the snapshot's 0..1000 units.
       */
      z.object({
        kind: z.literal("widgets"),
        do: z.enum(WIDGET_ACTIONS),
        target: z.string().min(1).max(200),
        spot: z.enum(WIDGET_SPOTS).optional(),
        at: z.object({ x: z.number().min(0).max(1000), y: z.number().min(0).max(1000) }).optional(),
        size: z.enum(WIDGET_RESIZES).optional(),
      }),
      /** Times are local, such as "2026-12-20T18:00". A date alone means all day. */
      z.object({ kind: z.literal("reminder"), title: z.string().min(1).max(200), at: localTime.optional() }),
      z.object({
        kind: z.literal("event"),
        title: z.string().min(1).max(200),
        from: localTime,
        to: localTime.optional(),
        place: z.string().max(200).optional(),
      }),
      z.object({ kind: z.literal("note"), title: z.string().min(1).max(200), text: z.string().max(4000) }),
      z.object({
        kind: z.literal("meeting"),
        title: z.string().min(1).max(200),
        from: localTime,
        to: localTime.optional(),
        place: z.string().max(200).optional(),
        task: z.string().min(1).max(200),
        minutesBefore: z.number().int().min(1).max(10080),
      }),
      z.object({
        kind: z.literal("mailDraft"),
        subject: z.string().min(1).max(200),
        text: z.string().min(1).max(4000),
        recipient: z.string().max(254).optional(),
      }),
      z.object({ kind: z.literal("readCalendar"), from: localTime, to: localTime }),
      z.object({ kind: z.literal("readReminders") }),
      /** Browser tabs, in Chrome, Brave and Safari when they are open. */
      z.object({ kind: z.literal("tabs") }),
      z.object({ kind: z.literal("goToTab"), query: z.string().min(1).max(200) }),
      z.object({ kind: z.literal("closeTab"), query: z.string().min(1).max(200) }),
      /** An AppleScript the AI wrote. The app checks it and shows it; it runs only after a click. */
      z.object({ kind: z.literal("script"), about: z.string().min(1).max(80), script: z.string().min(1).max(3000) }),
      /** A program with its arguments, never a shell line. Only a few that just read run without a click. */
      z.object({
        kind: z.literal("command"),
        program: z.string().min(1).max(100),
        arguments: z.array(z.string().max(500)).max(20),
        folder: z.string().max(500).optional(),
      }),
    ]),
  }),
  /** Nobody waits for that action any more. If it hasn't started, it never will. */
  z.object({ type: z.literal("app.cancel"), id: z.string() }),
  /** Every robot, after each change. The dock shows them, newest first. */
  z.object({
    type: z.literal("jobs"),
    jobs: z
      .array(
        z.object({
          id: z.string(),
          robot: z.string().max(20),
          name: z.string().max(40),
          kind: z.enum(["coding", "research", "files"]),
          state: z.enum(["queued", "running", "question", "done", "failed", "stopped"]),
          color: z.number().int().min(0).max(7),
          /** The status line, such as "Editing Login.tsx". */
          line: z.string().max(120),
          question: z.object({ text: z.string().max(200), options: z.array(z.string().max(40)).max(3) }).optional(),
          summary: z.string().max(1200).optional(),
          /** Where it works or saves, such as "Desktop › Toothbrush". */
          place: z.string().max(80).optional(),
          buttons: z.array(z.enum(JOB_BUTTONS)),
        }),
      )
      .max(20),
  }),
  /**
   * The answer ended with this question, so the notch keeps it until the user replies. options: ready
   * answers for buttons. Comes just before turn.done.
   */
  z.object({
    type: z.literal("turn.question"),
    turnId,
    text: z.string().min(1).max(300),
    options: z.array(z.string().min(1).max(40)).max(3),
  }),
  /** The saved conversation, newest first: what the user said and what Mitra really spoke. */
  z.object({
    type: z.literal("history"),
    entries: z
      .array(z.object({ id: z.string(), threadId: z.string().optional(), at: z.string().max(40), question: z.string().max(2000), reply: z.string().max(4000) }))
      .max(100),
  }),
  /**
   * One short sentence for the notch that belongs to no turn, such as "Can't reach Sarvam. Using your
   * Mac's voice." It is ready to show as it is, and an answer that is going on just carries on.
   */
  z.object({ type: z.literal("notice"), message: z.string().min(1).max(200) }),
  z.object({ type: z.literal("turn.done"), turnId }),
  z.object({ type: z.literal("turn.empty"), turnId }),
  /** message is ready to show to the user as it is. */
  z.object({ type: z.literal("turn.failed"), turnId, message: z.string() }),
]);
export type HelperMessage = z.infer<typeof HelperMessage>;

/** Read one line from the app. Throws if it is not a message we know. */
export function parseAppMessage(text: string): AppMessage {
  return AppMessage.parse(JSON.parse(text));
}

/** Write one message as a single line. JSON escapes line breaks inside text, so this is safe. */
export function encode(message: HelperMessage): string {
  return JSON.stringify(message) + "\n";
}
