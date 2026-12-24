/**
 * Reads GitHub Actions builds: which repositories the user pushed to lately, their newest build, and
 * that build's jobs.
 *
 * Where it fits: builds/watcher.ts asks this for a build every few seconds, and turns the answer into a
 * live widget. Two ways in, so it works on any Mac:
 *
 *   GITHUB_TOKEN in .env  ──▶ fetch https://api.github.com/...
 *   no token              ──▶ the `gh` command, if it is installed and signed in (`gh api ...`)
 *
 * Both give the same JSON. Everything GitHub says is data: names and commit titles are only shown.
 */
import { execFile as nodeExecFile } from "node:child_process";
import { existsSync } from "node:fs";

/** One GET of GitHub's API, such as "repos/owner/name/actions/runs?per_page=1". */
export interface GitHub {
  get(path: string, signal: AbortSignal): Promise<unknown>;
}

/** Why GitHub can't be read. The ability turns these into words for the user. */
export class GitHubProblem extends Error {
  readonly problem: "no_access" | "not_found" | "unavailable";
  constructor(problem: "no_access" | "not_found" | "unavailable") {
    super(problem);
    this.problem = problem;
  }
}

const API = "https://api.github.com/";
/** Apps don't get the terminal's search path, so `gh` is looked for in the usual places. */
const GH_PLACES = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"];
const LIMIT_MS = 8000;

type ExecFile = (
  file: string,
  args: string[],
  options: { signal: AbortSignal; timeout: number; maxBuffer: number },
  done: (error: Error | null, stdout: string, stderr: string) => void,
) => void;

export function createGitHub(options: {
  token?: string | undefined;
  fetch?: typeof fetch;
  execFile?: ExecFile;
  ghPlaces?: string[];
}): GitHub {
  const token = options.token?.trim();
  if (token) {
    const get = options.fetch ?? fetch;
    return {
      async get(path, signal) {
        let response: Response;
        try {
          response = await get(API + path, {
            headers: {
              accept: "application/vnd.github+json",
              authorization: `Bearer ${token}`,
              "x-github-api-version": "2022-11-28",
              "user-agent": "Mitra",
            },
            signal: AbortSignal.any([signal, AbortSignal.timeout(LIMIT_MS)]),
          });
        } catch (error) {
          signal.throwIfAborted();
          throw new GitHubProblem("unavailable");
        }
        if (response.status === 401 || response.status === 403) throw new GitHubProblem("no_access");
        if (response.status === 404) throw new GitHubProblem("not_found");
        if (!response.ok) throw new GitHubProblem("unavailable");
        return response.json();
      },
    };
  }
  const run = options.execFile ?? (nodeExecFile as unknown as ExecFile);
  const gh = (options.ghPlaces ?? GH_PLACES).find((place) => existsSync(place));
  return {
    get(path, signal) {
      if (!gh) return Promise.reject(new GitHubProblem("no_access"));
      // A list of arguments, never a shell line, so nothing in `path` can run as a command.
      return new Promise((resolve, reject) => {
        run(gh, ["api", path], { signal, timeout: LIMIT_MS, maxBuffer: 4_000_000 }, (error, stdout, stderr) => {
          if (signal.aborted) return reject(signal.reason);
          if (error) {
            const said = `${stderr}`.toLowerCase();
            if (said.includes("not found") || said.includes("404")) return reject(new GitHubProblem("not_found"));
            if (said.includes("auth") || said.includes("login") || said.includes("401")) {
              return reject(new GitHubProblem("no_access"));
            }
            return reject(new GitHubProblem("unavailable"));
          }
          try {
            resolve(JSON.parse(stdout));
          } catch {
            reject(new GitHubProblem("unavailable"));
          }
        });
      });
    },
  };
}
