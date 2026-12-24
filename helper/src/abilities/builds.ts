/**
 * The ability to watch a GitHub Actions build in a live card.
 *
 * Where it fits: one of the abilities in index.ts. builds/watcher.ts does the watching and sends the
 * card to the Mac app; this file only picks the repository and tells the AI what the card says.
 *
 *   "watch my build"         ──▶ watch_builds()            ──▶ newest build among recent repositories
 *   "how's the mitra build" ──▶ watch_builds("mitra")    ──▶ checks again now, the same card updates
 *   "stop watching"          ──▶ control_widgets (widgets.ts) closes the card, which stops the watch
 */
import { z } from "zod";
import { GitHubProblem, type GitHub } from "../builds/github.ts";
import { BuildWatcher, chooseRepository, describe } from "../builds/watcher.ts";
import type { Ability } from "./types.ts";

const watchInput = z.object({
  repository: z
    .string()
    .trim()
    .max(140)
    .optional()
    .describe('The repository as the user said it: "owner/name" or just its name. Leave it out for their newest build'),
});

/** Words for the AI when GitHub can't be read. */
function problemText(error: unknown): string {
  if (!(error instanceof GitHubProblem)) throw error;
  switch (error.problem) {
    case "no_access":
      return "Not done: Mitra can't read GitHub yet. The user can add a GITHUB_TOKEN to Mitra's .env file, or install GitHub's gh tool and sign in with gh auth login. Tell them in one short sentence.";
    case "not_found":
      return "Not done: GitHub has no such repository, or it isn't visible to this account. Ask which repository they mean.";
    case "unavailable":
      return "It failed: GitHub didn't answer. Tell the user in one short sentence.";
  }
}

export function buildAbilities(deps: { github: () => GitHub; watcher: BuildWatcher }): Ability<any>[] {
  const watch: Ability<z.infer<typeof watchInput>> = {
    name: "watch_builds",
    description: "Show the newest GitHub Actions build of a repository in a live card that updates itself.",
    input: watchInput,
    rules: `watch_builds: for "watch my build", "is the build passing", "how's the deploy going" and the like. It opens a live card under the menu bar that keeps updating, and turns green or red when the build ends. Answer in one or two short sentences with the state and the job that matters, and draw nothing yourself. Call it again for "how's it going now".`,
    async run({ repository }, { signal }) {
      let chosen: string | undefined;
      try {
        const choice = await chooseRepository(deps.github(), repository, signal);
        if ("ask" in choice) return `Two or more repositories match: ${choice.ask.join(", ")}. Ask which one.`;
        if ("none" in choice) {
          return choice.none.length
            ? `No build found${repository ? ` for "${repository}"` : ""}. The user's recent repositories are: ${choice.none.join(", ")}. Ask which one.`
            : "No repositories were found for this GitHub account.";
        }
        chosen = choice.repo;
        const widget = await deps.watcher.watch(choice.repo, signal);
        if (!widget) return `${choice.repo} has no GitHub Actions builds yet. Mitra keeps an eye on it and shows a card when one starts.`;
        return `${describe(widget)} The live card is on screen and updates itself.`;
      } catch (error) {
        signal.throwIfAborted();
        // The watch is named after the repository GitHub knows ("jai/mitra"), not the words said.
        if (chosen) deps.watcher.stop(`build:${chosen}`);
        return problemText(error);
      }
    },
  };
  return [watch];
}
