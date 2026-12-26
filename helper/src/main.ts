/**
 * Where the helper starts. The Mac app runs this file and talks to it through three pipes:
 *
 *   stdin   ◀── messages from the app, one line of JSON each
 *   stdout  ──▶ messages to the app, and nothing else: any other text would confuse the app
 *   stderr  ──▶ the log: timings and short notes, never keys, words, sound or screen
 *
 * This file only connects things. What happens during a question and answer is in turn.ts.
 */
import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";
import { createAbilities } from "./abilities/index.ts";
import { CHEAP_MODEL, createModel, DEFAULT_MODEL, MODELS } from "./models/catalog.ts";
import { noteAboutNow } from "./note.ts";
import { encode, parseAppMessage } from "./protocol.ts";
import type { ApiKeys, AppMessage, HelperMessage, JobButton } from "./protocol.ts";
import { createPhotoDownload, createSightPhotos } from "./photos.ts";
import { execFile } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";
import { rowFor, buttonsFor } from "./abilities/jobs.ts";
import { searchAbility } from "./abilities/search.ts";
import { weatherAbility } from "./abilities/weather.ts";
import { AppActions } from "./actions/appActions.ts";
import { createGitHub } from "./builds/github.ts";
import { messageFor, ServiceError } from "./errors.ts";
import { withTimeLimit } from "./streams.ts";
import { checkKey } from "./settings/keyCheck.ts";
import { sampleFor } from "./settings/voiceSample.ts";
import { createGoogleAuth } from "./google/auth.ts";
import { createGmail } from "./google/gmail.ts";
import { keychainSecret } from "./google/keychain.ts";
import { JobManager } from "./jobs/manager.ts";
import { ConversationStore } from "./history/store.ts";
import { MemoryBook } from "./memory/book.ts";
import { Learner } from "./memory/learner.ts";
import { JobStore } from "./jobs/store.ts";
import { claudeReadiness, codingRobot } from "./robots/coding.ts";
import { merge } from "./robots/projectCopy.ts";
import { filesRobot } from "./robots/files.ts";
import { undoMoves } from "./robots/moves.ts";
import { researchRobot } from "./robots/research.ts";
import { BuildWatcher } from "./builds/watcher.ts";
import { AppPlaces } from "./places/appPlaces.ts";
import { createBrave } from "./search/brave.ts";
import { createVisualAssist } from "./models/visualAnswer.ts";
import { createSarvam } from "./speech/sarvam.ts";
import { VoiceBackup } from "./speech/backup.ts";
import { createMacVoice } from "./speech/macVoice.ts";
import { cachedVoice } from "./speech/cache.ts";
import { createVoice } from "./speech/voices.ts";
import { writeOpening } from "./opening.ts";
import { mergeKeys, TurnRunner } from "./turn.ts";
import { WalkBook } from "./walk/book.ts";
import { WalkGuide } from "./walk/guide.ts";
import { walkthroughAbilities } from "./abilities/walkthrough.ts";
import { createOpenMeteo } from "./weather/openMeteo.ts";

function log(text: string): void {
  process.stderr.write(`helper: ${text}\n`);
}

/**
 * Read the developer's .env file, if there is one. The values stay in this variable and never go
 * into process.env, where every library and child process could see them.
 */
function readEnvFile(path: string | undefined): Record<string, string | undefined> {
  if (!path) return {};
  try {
    return parseEnv(readFileSync(path, "utf8"));
  } catch {
    return {}; // No such file is normal: the keys may come from Settings instead.
  }
}

const loadStarted = performance.now();
const envFile = readEnvFile(process.env.MITRA_ENV_FILE);
if (performance.now() - loadStarted > 250) log("configuration_read " + Math.round(performance.now() - loadStarted) + " ms");

// The current settings. "configure" replaces them; until then only the .env file counts.
let keys: ApiKeys = mergeKeys({}, envFile);
let modelId: string = DEFAULT_MODEL;
let fast = false;
let voiceId = "";
let region: string | undefined;
const weatherService = () => createOpenMeteo({ region, timing: (event, ms) => log(event + " " + Math.round(ms) + " ms") });
let forecasts = weatherService();
let city: string | undefined;
let learns = true;

const send = (message: HelperMessage) => void process.stdout.write(encode(message));

/** Places come from the app, because only the app may know where the user is. */
const places = new AppPlaces(send);

/** Typing and controlling apps: the app decides what may run, the helper only asks. */
const actions = new AppActions(send);

/**
 * Memory: plain files the user can open from Settings. The learning pass uses the cheap model at low
 * effort, whatever model answers, because it runs after most conversations.
 */
const memoryFolder = process.env.MITRA_MEMORY_DIR ?? join(homedir(), "Library", "Application Support", "Mitra", "memory");
const memory = new MemoryBook(memoryFolder);
try {
  memory.ensure();
} catch {
  log("couldn't make the memory folder");
}
const learner = new Learner({
  book: memory,
  model: () => createModel(CHEAP_MODEL, keys),
  enabled: () => learns,
  log: (event, ms) => log(`${event} ${Math.round(ms)} ms`),
});

/** What was said, for the user to look back at in the notch. Saved on this Mac only. */
const conversations = new ConversationStore(
  process.env.MITRA_HISTORY_DIR ?? join(homedir(), "Library", "Application Support", "Mitra", "conversations"),
);
const sendHistory = () => send({ type: "history", entries: conversations.newest() });

/** GitHub builds: with GITHUB_TOKEN from .env, or else the gh command if it is signed in. */
const github = () => createGitHub({ token: envFile.GITHUB_TOKEN });
const builds = new BuildWatcher({ github, send });

// Background robots. Research uses the cheap model, coding uses the Claude Code on this Mac.
const jobStore = new JobStore(
  process.env.MITRA_JOBS_DIR ?? join(homedir(), "Library", "Application Support", "Mitra", "jobs"),
);
/**
 * Gmail, with Jai's own Google app (GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET in .env, see
 * docs/gmail-setup.md). The sign-in page opens in the browser; only Google's own page may be opened.
 */
const google = createGoogleAuth({
  clientId: () => envFile.GOOGLE_CLIENT_ID,
  clientSecret: () => envFile.GOOGLE_CLIENT_SECRET,
  secrets: keychainSecret(),
  openUrl: (url) => {
    if (url.startsWith("https://accounts.google.com/")) execFile("/usr/bin/open", [url], () => {});
  },
});
const gmail = createGmail(google);
/** One download for search and cards: a photo the search checked reaches its card at once. */
const photo = createPhotoDownload();
const claudeReady = claudeReadiness();
const jobs = new JobManager({
  store: jobStore,
  robots: {
    research: researchRobot({
      model: () => createModel(CHEAP_MODEL, keys),
      abilities: [
        searchAbility(() => createBrave({ key: keys.brave, region })),
        weatherAbility({ weather: () => forecasts, city: () => city }),
      ],
    }),
    coding: codingRobot({
      jobFolder: (id) => jobStore.folderFor(id),
      apiModel: () => createModel(modelId, keys),
    }),
    files: filesRobot({ model: () => createModel(CHEAP_MODEL, keys), jobFolder: (id) => jobStore.folderFor(id) }),
  },
});
/** The dock gets the whole list after a change, at most four times a second. */
let jobsTimer: NodeJS.Timeout | undefined;
const sendJobs = () => {
  if (jobsTimer) return;
  jobsTimer = setTimeout(() => {
    jobsTimer = undefined;
    send({ type: "jobs", jobs: jobs.list().map(rowFor) });
  }, 250);
};
jobs.onChange(sendJobs);
const merging = new Set<string>();

/** A button in the dock. Only a button that the row offers right now does anything. */
async function jobButton(id: string, button: JobButton) {
  const job = jobs.get(id);
  if (!job || !buttonsFor(job).includes(button)) return;
  switch (button) {
    case "stop":
      jobs.stop(id);
      break;
    case "retry":
      jobs.retry(id);
      break;
    case "dismiss":
      jobs.dismiss(id);
      break;
    case "undo": {
      if (job.kind !== "files" || job.undone || merging.has(id)) return; // a double click undoes once
      merging.add(id);
      try {
        jobs.update(id, { undone: undoMoves(join(jobStore.folderFor(id), "moves.jsonl")) });
      } catch {
        jobs.update(id, { problem: "I couldn't put every file back. Some may already have moved again." });
      } finally {
        merging.delete(id);
      }
      break;
    }
    // Both open only what the robot itself made, and only after the user's click.
    case "view":
      if (job.result?.file) execFile("open", [job.result.file], () => {});
      break;
    case "reveal":
      execFile("open", job.result?.file ? ["-R", job.result.file] : [job.place ?? homedir()], () => {});
      break;
    case "open":
      if (job.copy) execFile("open", ["-a", "Visual Studio Code", job.copy.path], (error) => error && execFile("open", [job.copy!.path], () => {}));
      break;
    case "merge": {
      if (!job.copy || !job.place || merging.has(id)) return; // a double click merges once
      merging.add(id);
      try {
        const result = await merge(job.place, job.copy.path, job.copy.branch, job.name);
        jobs.update(id, result.merged ? { merged: result.into } : { problem: result.why });
      } finally {
        merging.delete(id);
      }
      break;
    }
  }
}

/** Guided walkthroughs. Finished ones are kept beside the memory files, so the next time is faster. */
const walks = new WalkGuide({
  book: new WalkBook(memoryFolder),
  send: (message) => {
    if (message.type === "walk.step") {
      logWalk(`step ${message.step} asks for ${message.waitFor}, ${message.words ? "by its words" : "by position"}`);
    } else if (message.type === "walk.end") {
      logWalk(`ended: ${message.reason}`);
    }
    send(message);
  },
});

/**
 * One line per walkthrough event, with the time, so a walkthrough that went wrong can be followed:
 *   walk 23:40:38 step 2 asks for scroll_down, by position
 *   walk 23:40:45 step 2 got scrolled
 * Only the kind of step and the kind of action. Never the goal, the button's words, an app or a title.
 */
function logWalk(what: string): void {
  log(`walk ${new Date().toTimeString().slice(0, 8)} ${what}`);
}

/** When the chosen voice doesn't answer, the Mac's own voice reads the rest. */
const backup = new VoiceBackup({
  mac: createMacVoice(),
  tell: (message) => {
    log("the Mac's voice took over");
    send({ type: "notice", message });
  },
});

function makeChat() {
  return createModel(modelId, keys, { fast, onFastRefused: () => log("fast mode refused, answering at normal speed") });
}
let chat: ReturnType<typeof makeChat> | undefined;
let speech: ReturnType<typeof cachedVoice> | undefined;
const currentChat = () => chat ??= makeChat();

// The runner asks for its services at each turn, so it always gets the newest settings. It lives as
// long as the helper does, so changing a setting doesn't make it forget the conversation.
const runner = new TurnRunner({
  stt: () => createSarvam({ key: keys.sarvam }),
  tts: () => backup.behind(speech ??= cachedVoice(createVoice(voiceId, keys))),
  model: currentChat,
  visualAssist: createVisualAssist(() => keys.sarvam, fetch, log),
  opening: (ask, signal) => writeOpening(currentChat(), ask, signal),
  modelService: () => {
    // createModel uses the default model for an ID it doesn't know, so we do the same here.
    const id = MODELS.some((m) => m.id === modelId) ? modelId : DEFAULT_MODEL;
    const vendor = MODELS.find((m) => m.id === id)!.vendor;
    return { sarvam: "Sarvam", anthropic: "Anthropic", openai: "OpenAI" }[vendor] as "Sarvam" | "Anthropic" | "OpenAI";
  },
  walk: walks,
  abilities: [
    ...createAbilities({
      search: () => createBrave({ key: keys.brave, region }),
      photo,
      weather: () => forecasts,
      city: () => city,
      places,
      send,
      builds: { github, watcher: builds },
      gmail: () => gmail,
      jobs,
      codingReady: async () => {
        const info = MODELS.find((m) => m.id === modelId) ?? MODELS.find((m) => m.id === DEFAULT_MODEL)!;
        const hasKey = Boolean(keys[info.vendor]);
        if (hasKey) return undefined;
        return claudeReady();
      },
      actions,
      memory,
    }),
    // The runner is made in this same statement, so it is looked up only when a turn runs.
    ...walkthroughAbilities(walks, (turnId) => runner.turnInfo(turnId)),
  ],
  memory: () => {
    try {
      return memory.note();
    } catch {
      return ""; // an unreadable file only means this answer goes without memory
    }
  },
  heard: (exchange) => learner.heard(exchange),
  said: (exchange) => {
    conversations.add(exchange);
    sendHistory();
  },
  notes: () => jobs.notes() + actions.note(),
  cardNews: () => actions.news(),
  notesHeard: () => jobs.notesHeard(),
  answerRobot: (id, words) => ({ ok: jobs.answer(id, words), robot: jobs.get(id)?.robot ?? "" }),
  photo,
  sightPhoto: createSightPhotos(),
  noteAboutNow: () => noteAboutNow(new Date(), region, city),
  send,
  log: (event, ms) => log(`${event} ${Math.round(ms)} ms`),
});

/** The sample that is being made. Only one at a time: pressing play on another voice stops it. */
let sample: AbortController | undefined;

/** Settings > Voice > play. */
async function tryVoice(id: string, voice: string) {
  sample?.abort();
  const mine = (sample = new AbortController());
  try {
    const speaker = createVoice(voice, keys, true);
    // Auditions should never silently substitute another speaker. Bound the wait
    // even if a provider stalls after delivering the first part of a sample.
    const sound = withTimeLimit({
      open: (signal) => speaker.speak(sampleFor(voice), signal),
      signal: mine.signal,
      firstMs: 14_000,
      gapMs: 8_000,
      tooLate: new ServiceError(speaker.service, "unavailable"),
    });
    for await (const pcm of sound) {
      if (mine.signal.aborted) return;
      send({ type: "voice.sample", id, pcm: Buffer.from(pcm).toString("base64") });
    }
    if (!mine.signal.aborted) send({ type: "voice.sampleEnd", id });
  } catch (error) {
    if (!mine.signal.aborted) send({ type: "voice.sampleEnd", id, message: messageFor(error) });
  } finally {
    if (sample === mine) sample = undefined;
  }
}

function handle(message: AppMessage): void {
  switch (message.type) {
    case "configure":
      keys = mergeKeys(message.keys, envFile);
      modelId = message.model;
      fast = message.fast ?? false;
      voiceId = message.voiceId;
      if (region !== message.region || city !== message.city) {
        region = message.region;
        city = message.city;
        forecasts = weatherService();
      }
      learns = message.learn ?? true;
      chat = undefined;
      speech = undefined;
      backup.reset(); // perhaps there is a new key
      break;
    case "turn.start":
      sample?.abort();
      runner.start(message.turnId, message.jobId);
      break;
    case "turn.audio":
      runner.audio(message.turnId, Buffer.from(message.pcm, "base64"));
      break;
    case "turn.end":
      // Not awaited on purpose: we must keep reading, or we would miss a turn.cancel.
      void runner.end(message.turnId, message.focus);
      break;
    case "turn.text":
      sample?.abort();
      void runner.reply(message.turnId, message.text, message.focus);
      break;
    case "turn.card":
      void runner.cardDone(message.turnId);
      break;
    case "history.local":
      // Display verified Mac actions locally without adding them to model prompts.
      conversations.add({turnId: message.turnId, threadId: message.id, question: message.summary, lines: [message.text]});
      sendHistory();
      break;
    case "history.clear":
      forecasts = weatherService();
      speech = undefined;
      runner.resetSession();
      conversations.clear();
      sendHistory();
      break;
    case "session.reset":
      forecasts = weatherService();
      speech = undefined;
      runner.resetSession();
      break;
    case "turn.screen":
      runner.screen(message.turnId, message);
      break;
    case "turn.cancel":
      runner.cancel(message.turnId, message.linesPlayed);
      break;
    case "walk.next":
      logWalk(`step ${message.step} got ${message.happened.join(" + ")}`);
      // Not awaited, like turn.end.
      void runner.walkNext(message.turnId, message);
      break;
    case "walk.stop":
      logWalk(`stopped on the Mac: ${message.why}`);
      walks.stoppedByUser(message.walkId);
      break;
    case "places.found":
      places.answer(message);
      break;
    case "widget.closed":
      // The app has two kinds of widgets the helper keeps facts about: the drawing and build cards.
      if (message.id === "drawing") runner.drawingClosed();
      else builds.closed(message.id);
      break;
    case "key.check":
      // checkKey never throws, whatever the service answers.
      void checkKey(message.service, message.key ?? keys[message.service]).then((result) =>
        send({ type: "key.checked", id: message.id, result }),
      );
      break;
    case "voice.try":
      void tryVoice(message.id, message.voiceId);
      break;
    case "google.disconnect":
      void google.disconnect?.().then(
        (revoked) => log(revoked ? "google disconnected and revoked" : "google disconnected (revoke not confirmed)"),
        () => log("google disconnect failed"),
      );
      break;
    case "job.do":
      // Unawaited, so it must never reject: an unhandled rejection would stop the helper and
      // every robot with it.
      jobButton(message.id, message.button).catch(() => log("a dock button failed"));
      break;
    case "job.answer":
      jobs.answer(message.id, message.text);
      break;
    case "app.did":
      actions.answer(message);
      break;
    case "app.outcome":
      actions.outcome(message);
      break;
  }
}

// A pipe delivers bytes, not lines: one chunk may hold half a message, or three. We keep the
// unfinished message in `pieces` until its line break arrives. setEncoding does the same for
// letters such as "प", which are several bytes long and can also be cut in half.
//
// Snapshots make a message several megabytes long, so it arrives in a hundred chunks or more. We
// look for line breaks only in the new chunk, and join the pieces once, when the line is complete.
let pieces: string[] = [];
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk: string) => {
  // "end of A \n whole B \n start of C" gives three parts. Only the last has no line break yet.
  const parts = chunk.split("\n");
  const unfinished = parts.pop() ?? "";
  for (const part of parts) {
    const line = pieces.join("") + part;
    pieces = [];
    if (!line.trim()) continue;
    let message: AppMessage;
    try {
      message = parseAppMessage(line);
    } catch {
      // Don't log the error itself: it can quote the line, which may hold a key.
      log("ignored a line that is not a known message");
      continue;
    }
    try {
      handle(message);
    } catch {
      // One message failing (a full disk while saving a job, say) must not stop the helper or
      // drop the other lines in this chunk. Log only the type: the message may hold a key.
      log(`handling ${message.type} failed`);
    }
  }
  pieces.push(unfinished);
});

// When the pipes close, the app has quit or crashed, so there is nobody left to help.
process.stdin.on("end", () => process.exit(0));
process.stdin.on("error", () => process.exit(0));
process.stdout.on("error", () => process.exit(0));

process.stdout.write(encode({ type: "ready" }));
sendHistory();
sendJobs(); // robots saved from last time, such as one that has a question
// The app quits us with SIGTERM. Node would die without running "exit" handlers, leaving a
// Claude Code robot (its own process group) editing on with nobody watching. Exit properly.
for (const signal of ["SIGTERM", "SIGINT", "SIGHUP"] as const) process.on(signal, () => process.exit(0));
process.on("exit", () => {
  jobs.shutDown();
  learner.stop(); // what is still waiting stays in .pending.json and is learned from next time
});
