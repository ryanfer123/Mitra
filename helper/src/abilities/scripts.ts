/**
 * Anything the built-in abilities can't do: a small AppleScript, or a terminal command. Both are shown
 * to the user on a card and run only after their click, except a short list of commands that only read,
 * such as `git status`. The Mac app decides that, in code, so a web page can't talk its way past it.
 *
 *   "turn on dark mode"                      ──▶ run_script  ──▶ card with the script ──▶ click ──▶ runs
 *   "anything uncommitted in mitra?"        ──▶ run_command ──▶ git status (reads only, runs at once)
 *   "run the tests in readflow"              ──▶ run_command ──▶ card with the exact command ──▶ click
 */
import { z } from "zod";
import type { AppActions } from "../actions/appActions.ts";
import { plain } from "../note.ts";
import type { Ability } from "./types.ts";
import { findProject } from "./jobs.ts";

const scriptInput = z.object({
  about: z.string().trim().min(1).max(80).describe("What it does, in a few plain words, such as \"Turn on dark mode\""),
  script: z.string().min(1).max(3000).describe("The AppleScript. No shell commands, no other scripts, no typed keys"),
});
const commandInput = z.object({
  program: z.string().trim().min(1).max(100).describe('The program alone, such as "git" or "npm"'),
  arguments: z.array(z.string().max(500)).max(20).default([]).describe('Each argument on its own, such as ["status"]'),
  project: z.string().trim().max(300).optional().describe("The project folder to run it in, as a path or its name"),
});

export function scriptAbilities(deps: { actions: AppActions; places?: string[] }): Ability<any>[] {
  const script: Ability<z.infer<typeof scriptInput>> = {
    name: "run_script",
    description: "Run a small AppleScript on the Mac, after the user clicks Run on a card that shows it.",
    input: scriptInput,
    rules: `run_script and run_command: only when no other ability does it. Never say that it ran while a card is waiting: say the card is there to click. A script may not use do shell script, keystrokes or clicks; for terminal work use run_command, which takes the program and each argument separately, never a shell line.`,
    async run({ about, script }, { signal, turnId }) {
      return (await deps.actions.do(turnId, { kind: "script", about, script }, signal)).text;
    },
  };
  const command: Ability<z.infer<typeof commandInput>> = {
    name: "run_command",
    description: "Run a terminal command in one of the user's projects. Commands that only read run at once; any other waits for a click.",
    input: commandInput,
    rules: "",
    async run({ program, arguments: args, project }, { signal, turnId }) {
      let folder: string | undefined;
      if (project) {
        const found = findProject(project, deps.places);
        if ("choose" in found) return `Not done: several projects match: ${found.choose.join(", ")}. Ask which one.`;
        if ("none" in found) return `Not done: no Git project called "${plain(project)}" was found. Ask where it is.`;
        folder = found.path;
      }
      return (await deps.actions.do(turnId, { kind: "command", program, arguments: args, ...(folder ? { folder } : {}) }, signal)).text;
    },
  };
  return [script, command];
}
