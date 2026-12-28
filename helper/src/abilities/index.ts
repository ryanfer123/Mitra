/**
 * The list of everything the agent can look up, and the code that runs it.
 *
 * Where it fits: main.ts makes the list once. turn.ts offers it to the model with every question, and
 * calls runAbility() when the model asks for something.
 *
 * To add an ability: write one file like weather.ts, then add one line to createAbilities().
 */
import { SearchSetupRequired } from "../search/sarvam.ts";
import { z } from "zod";
import { ServiceError } from "../errors.ts";
import type { Tool } from "../models/types.ts";
import type { Places } from "../places/appPlaces.ts";
import type { DownloadPhoto } from "../photos.ts";
import type { GitHub } from "../builds/github.ts";
import type { BuildWatcher } from "../builds/watcher.ts";
import type { JobManager } from "../jobs/manager.ts";
import type { AppActions } from "../actions/appActions.ts";
import { buildAbilities } from "./builds.ts";
import { githubAbilities } from "./github.ts";
import { mailAbilities } from "./mail.ts";
import type { Gmail } from "../google/gmail.ts";
import { controlAbilities } from "./control.ts";
import { plannerAbilities } from "./planner.ts";
import { scriptAbilities } from "./scripts.ts";
import { tabsAbility } from "./tabs.ts";
import { jobAbilities } from "./jobs.ts";
import { memoryAbilities } from "./memory.ts";
import type { MemoryBook } from "../memory/book.ts";
import { placesAbility } from "./places.ts";
import { searchAbility } from "./search.ts";
import type { Ability, AbilityContext } from "./types.ts";
import { videoAbilities, type VideoDeps } from "./videos.ts";
import { weatherAbility } from "./weather.ts";
import { widgetsAbility } from "./widgets.ts";

export type AbilityDeps = {
  search: Parameters<typeof searchAbility>[0];
  /** The remembering photo download the cards use, so a search can check pictures first. */
  photo?: DownloadPhoto;
  places: Places;
  /** GitHub builds in a live card. Left out, the agent can't watch builds. */
  builds?: { github: () => GitHub; watcher: BuildWatcher };
  /** The user's Gmail: search, read and drafts. Left out, the agent can't use mail. */
  gmail?: () => Gmail;
  /** Background robots. Left out, the agent can't start any. */
  jobs?: JobManager;
  /** Whether coding robots can work (Claude Code signed in): undefined for yes, or why not. */
  codingReady?: () => Promise<string | undefined>;
  /** Typing and controlling apps on the Mac. Left out, the agent can't. */
  actions?: AppActions;
  /** The memory files. Left out, the agent can't remember or forget on request. */
  memory?: MemoryBook;
} & Parameters<typeof weatherAbility>[0] & VideoDeps;

// `any`, because every ability has its own kind of input. runAbility checks it before using it.
export function createAbilities(deps: AbilityDeps): Ability<any>[] {
  return [
    searchAbility(deps.search, deps.photo),
    weatherAbility(deps),
    placesAbility(deps.places),
    ...videoAbilities(deps),
    ...(deps.builds ? buildAbilities(deps.builds) : []),
    ...(deps.builds ? githubAbilities({ github: deps.builds.github }) : []),
    ...(deps.gmail ? mailAbilities(deps.gmail) : []),
    ...(deps.jobs ? jobAbilities(deps.jobs, undefined, undefined, deps.codingReady) : []),
    ...(deps.actions
      ? [
          widgetsAbility({ actions: deps.actions, watcher: deps.builds?.watcher }),
          ...controlAbilities({ actions: deps.actions, search: deps.search }),
          ...plannerAbilities(deps.actions),
          tabsAbility(deps.actions),
          ...scriptAbilities({ actions: deps.actions }),
        ]
      : []),
    ...(deps.memory ? memoryAbilities(deps.memory) : []),
  ];
}

/** An ability in the form the models expect. Its input is described by the same zod schema. */
export function toTool({ name, description, input }: Ability): Tool {
  // The "$schema" line only says which version of JSON Schema it is. The models don't need it.
  const { $schema: _, ...parameters } = z.toJSONSchema(input);
  return { name, description, parameters };
}

/** No ability may keep the user waiting longer than this. */
export const ABILITY_LIMIT_MS = 12_000;

/**
 * Run what the model asked for. It always gives back text for the model, also when something goes
 * wrong, so one failed search never ends the whole answer. It throws only if the user interrupted.
 */
export async function runAbility(
  abilities: Ability<any>[],
  call: { name: string; input: unknown },
  context: AbilityContext,
): Promise<string> {
  const ability = abilities.find(({ name }) => name === call.name);
  if (!ability) return "Not done: there is no such tool.";
  const checked = ability.input.safeParse(call.input);
  if (!checked.success) {
    const wrong = checked.error.issues.map(({ path }) => path.join(".") || "everything");
    return `Not done: wrong input (${wrong.join(", ")}).`;
  }

  const tooLate = AbortSignal.timeout(["search_web","find_videos"].includes(call.name) ? 45_000 : ABILITY_LIMIT_MS);
  const signal = AbortSignal.any([context.signal, tooLate]);
  try {
    // An ability that forgets to listen to the signal must not hang the answer either.
    const stopped = new Promise<never>((_, reject) =>
      signal.addEventListener("abort", () => reject(signal.reason), { once: true }),
    );
    return await Promise.race([ability.run(checked.data, { ...context, signal }), stopped]);
  } catch (error) {
    context.signal.throwIfAborted(); // The user interrupted: end everything quietly.
    return `It failed: ${reasonFor(error, tooLate.aborted)} Tell the user in one short sentence.`;
  }
}

/** Why it failed, in words the model can pass on to the user. */
function reasonFor(error: unknown, tooLate: boolean): string {
  if (error instanceof SearchSetupRequired) return "live search is off. Enable Sarvam web search under Settings → Integrations, or say ‘Search the web for …’ to use the browser. Never invent results.";
  if (!(error instanceof ServiceError)) return tooLate ? "it took too long." : "something went wrong.";
  const { service } = error;
  switch (error.problem) {
    case "missing_key":
      return `there is no ${service} key yet. The user can add one in Mitra's Settings.`;
    case "bad_key":
      return `${service} didn't accept the key. The user can check it in Mitra's Settings.`;
    case "limit":
      return `the ${service} limit is used up for now.`;
    case "refused":
    case "flagged":
      return `${service} refused the request.`;
    case "unavailable":
      return `${service} can't be reached.`;
  }
}
