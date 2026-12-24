/**
 * Tests for abilities/widgets.ts: the one tool that closes, moves and resizes Mitra's own widgets.
 * The Mac app is a fake that records what it was asked and gives the answer each test chooses.
 */
import { expect, it } from "vitest";
import { AppActions, type ActionStatus } from "../src/actions/appActions.ts";
import { createAbilities, runAbility } from "../src/abilities/index.ts";
import { ResultMemory } from "../src/abilities/results.ts";
import { widgetMatches, widgetsAbility } from "../src/abilities/widgets.ts";
import { BuildWatcher } from "../src/builds/watcher.ts";

function setup(answer: { status: ActionStatus; text?: string } = { status: "done" }) {
  const asked: unknown[] = [];
  const actions: AppActions = new AppActions((message) => {
    if (message.type !== "app.do") return;
    asked.push(message.action);
    queueMicrotask(() => actions.answer({ type: "app.did", id: message.id, ...answer }));
  }, "");
  // GitHub never has a build, so a watch exists without any card.
  const watcher = new BuildWatcher({ github: () => ({ get: async () => ({ workflow_runs: [] }) }), send: () => {} });
  const stop = new AbortController();
  const run = (input: unknown) =>
    runAbility([widgetsAbility({ actions, watcher })], { name: "control_widgets", input }, { signal: stop.signal, turnId: "t", results: new ResultMemory() });
  return { asked, watcher, stop, run };
}

it("passes each change on to the app", async () => {
  const t = setup();
  const changes = [
    { do: "close", target: "all" },
    { do: "move", target: "video", spot: "topRight" },
    { do: "move", target: "drawing:2", at: { x: 250, y: 400 } },
    { do: "resize", target: "drawing", size: "bigger" },
    { do: "pause", target: "video" },
    { do: "resume", target: "video" },
  ];
  for (const change of changes) expect(await t.run(change)).toBe("Done.");
  expect(t.asked).toEqual(changes.map((change) => ({ kind: "widgets", ...change })));
});

it("tells the AI the truth when there is no such widget", async () => {
  const t = setup({ status: "not_found", text: "Open now: drawing:1." });
  expect(await t.run({ do: "pause", target: "video" })).toBe("Not done: it wasn't found. Open now: drawing:1.");
});

it("asks for the missing half of a move or a resize, and refuses unknown words", async () => {
  const t = setup();
  expect(await t.run({ do: "move", target: "video" })).toContain("say where");
  expect(await t.run({ do: "resize", target: "video" })).toContain("which size");
  expect(await t.run({ do: "delete", target: "video" })).toContain("wrong input");
  expect(t.asked).toEqual([]);
});

it("stops watching a build when its card is closed, also when it has no card yet", async () => {
  const t = setup({ status: "not_found", text: "Nothing is open." });
  await t.watcher.watch("me/app", new AbortController().signal);
  await t.watcher.watch("me/app2", new AbortController().signal);
  expect(await t.run({ do: "close", target: "build:me/app" })).toContain("Stopped watching");
  expect(t.watcher.stop("build:me/app")).toBe(0); // stopped already
  expect(t.watcher.stop("build:me/app2")).toBe(1); // a similar name is another repository
});

it("keeps watching when the card is only moved, or when something else closes", async () => {
  const t = setup();
  await t.watcher.watch("me/app", new AbortController().signal);
  await t.run({ do: "move", target: "build", spot: "left" });
  await t.run({ do: "close", target: "video" });
  expect(t.watcher.stop()).toBe(1);
});

it("changes nothing after an interruption", async () => {
  const t = setup();
  t.stop.abort();
  await expect(t.run({ do: "close", target: "all" })).rejects.toThrow();
  expect(t.asked).toEqual([]);
});

it("matches an id, a kind or all, the same way as the app", () => {
  expect(widgetMatches("drawing:2", "drawing")).toBe(true);
  expect(widgetMatches("build:Me/App", "build:me/app")).toBe(true);
  expect(widgetMatches("video", "all")).toBe(true);
  expect(widgetMatches("build:me/app2", "build:me/app")).toBe(false);
});

it("is the only tool for widgets: the video and builds have no controls of their own", () => {
  const deps = { search: () => ({ search: async () => [] }), weather: () => ({ forecast: async () => undefined }), city: () => undefined, places: { find: async () => ({}) }, send: () => {} };
  const watcher = new BuildWatcher({ github: () => ({ get: async () => ({}) }), send: () => {} });
  const names = createAbilities({ ...deps, actions: new AppActions(() => {}), builds: { github: () => ({ get: async () => ({}) }), watcher } }).map(({ name }) => name);
  expect(names).toContain("control_widgets");
  expect(names).not.toContain("control_video");
  expect(names).not.toContain("stop_watching");
});
