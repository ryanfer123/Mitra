/**
 * A coding robot never works in the user's own project. It gets a copy, works there on its own
 * branch, and the user merges it back with one click when they are happy.
 *
 *   the project ──git clone──▶ jobs/<id>/copy  (no link to GitHub, branch mitra/<name>)
 *                                   │ Claude Code works and commits here
 *   the project ◀──fetch + merge ───┘ only when the user clicks Merge
 *
 * Every git command is run with a list of arguments, never a shell line. Uncommitted work in the
 * project is never stashed, reset or committed: it isn't in the copy, and the merge leaves it alone.
 */
import { execFile } from "node:child_process";
import { existsSync } from "node:fs";
import { userInfo } from "node:os";
import { join } from "node:path";

export class CopyProblem extends Error {}

/** Run git in a folder. Gives its output, or throws CopyProblem with git's first line. */
export function git(folder: string, args: string[], signal?: AbortSignal): Promise<string> {
  return new Promise((resolve, reject) => {
    execFile("git", ["-C", folder, ...args], { signal, timeout: 120_000, maxBuffer: 20_000_000 }, (error, stdout, stderr) => {
      if (error) return reject(new CopyProblem(`${stderr || error.message}`.trim().split("\n")[0] ?? "git failed"));
      resolve(stdout);
    });
  });
}

/** A branch name from the job's name: "Fix the login bug" ─▶ mitra/fix-the-login-bug. */
export function branchFor(name: string): string {
  const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40) || "job";
  return `mitra/${slug}`;
}

export async function makeCopy(
  project: string,
  jobDir: string,
  name: string,
  signal?: AbortSignal,
): Promise<{ path: string; branch: string; base: string; leftOut: number }> {
  if (!existsSync(join(project, ".git"))) throw new CopyProblem("That folder isn't a Git project.");
  if (existsSync(join(project, ".git", "MERGE_HEAD"))) throw new CopyProblem("The project is in the middle of a merge.");
  if (existsSync(join(project, ".gitmodules"))) throw new CopyProblem("Projects with submodules aren't supported yet.");
  const base = (await git(project, ["rev-parse", "HEAD"], signal).catch(() => {
    throw new CopyProblem("The project has no commits yet.");
  })).trim();
  const leftOut = (await git(project, ["status", "--porcelain"], signal)).split("\n").filter(Boolean).length;
  const path = join(jobDir, "copy");
  await git(jobDir, ["clone", "--no-hardlinks", "--quiet", project, path], signal);
  await git(path, ["remote", "remove", "origin"], signal);
  const branch = branchFor(name);
  await git(path, ["checkout", "--quiet", "-b", branch], signal);
  // The robot's commits are the user's own, with the project's Git name and email.
  for (const key of ["user.name", "user.email"]) {
    const value = (await git(project, ["config", key], signal).catch(() => "")).trim();
    if (value) await git(path, ["config", key, value], signal);
  }
  return { path, branch, base, leftOut };
}

/**
 * Turn a new, empty folder into a Git project with one empty commit, so what the robot makes can be
 * counted and gone back over. A Mac without a Git name gets one for this project only.
 */
export async function startProject(folder: string, signal?: AbortSignal): Promise<{ path: string; branch: string; base: string }> {
  await git(folder, ["init", "--quiet", "-b", "main"], signal);
  const me = userInfo().username;
  for (const [key, value] of [["user.name", me], ["user.email", `${me}@localhost`]] as const) {
    const known = (await git(folder, ["config", key], signal).catch(() => "")).trim();
    if (!known) await git(folder, ["config", key, value], signal);
  }
  await git(folder, ["commit", "--quiet", "--allow-empty", "-m", "Start the project"], signal);
  return { path: folder, branch: "main", base: (await git(folder, ["rev-parse", "HEAD"], signal)).trim() };
}

/** Commit whatever the robot left uncommitted, so the merge has everything. True if it did. */
export async function commitLeftovers(copy: string, message: string, signal?: AbortSignal): Promise<boolean> {
  const dirty = (await git(copy, ["status", "--porcelain"], signal)).trim();
  if (!dirty) return false;
  await git(copy, ["add", "--all"], signal);
  await git(copy, ["commit", "--quiet", "-m", message], signal);
  return true;
}

/** How much changed since the copy was made. */
export async function changesSince(copy: string, base: string, signal?: AbortSignal): Promise<{ files: number; added: number; removed: number }> {
  const stat = await git(copy, ["diff", "--shortstat", `${base}..HEAD`], signal);
  const number = (pattern: RegExp) => Number(pattern.exec(stat)?.[1] ?? 0);
  return { files: number(/(\d+) files? changed/), added: number(/(\d+) insertions?/), removed: number(/(\d+) deletions?/) };
}

/** The branch the project is on now, such as "main". */
export async function currentBranch(project: string): Promise<string> {
  return (await git(project, ["rev-parse", "--abbrev-ref", "HEAD"])).trim();
}

/**
 * Bring the robot's branch into the project's current branch with a merge commit. If git refuses or
 * there is a conflict, the merge is undone, so the project is exactly as it was.
 */
export async function merge(
  project: string,
  copy: string,
  branch: string,
  name: string,
): Promise<{ merged: true; into: string } | { merged: false; why: string }> {
  const into = await currentBranch(project);
  if (into === "HEAD") return { merged: false, why: "The project isn't on a branch right now." };
  try {
    await git(project, ["fetch", "--quiet", copy, branch]);
    await git(project, ["merge", "--no-ff", "-m", `Merge ${name}`, "FETCH_HEAD"]);
    return { merged: true, into };
  } catch (error) {
    if (existsSync(join(project, ".git", "MERGE_HEAD"))) await git(project, ["merge", "--abort"]).catch(() => {});
    const said = error instanceof CopyProblem ? error.message : "";
    const why = /conflict/i.test(said)
      ? "The same lines were changed in your project too, so nothing was merged."
      : /overwritten|local changes/i.test(said)
        ? "Your uncommitted changes touch the same files, so nothing was merged. Commit them, then try again."
        : "Git refused the merge, so nothing was changed.";
    return { merged: false, why };
  }
}
