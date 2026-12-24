/**
 * Where a robot may put something new: a folder for a new project, or a document.
 *
 * Where it fits: abilities/jobs.ts calls newFolder() when the user wants something built from nothing,
 * and robots/document.ts calls freeName() before it saves. Both keep the same two promises:
 *
 *   1. Only on the Desktop, in Documents or in Downloads (or a folder inside them).
 *   2. Never on top of something that exists: "Toothbrush" becomes "Toothbrush 2".
 *
 *   "Desktop/Toothbrush"  ──▶ ~/Desktop/Toothbrush      (made, empty)
 *   "Desktop"             ──▶ ~/Desktop/<the job's name>
 */
import { existsSync, mkdirSync } from "node:fs";
import { basename, dirname, extname, join, resolve } from "node:path";
import { checkPlace, tidyPlaces } from "./moves.ts";

/** A name that is safe as one file or folder name: no slashes, no leading dot, not too long. */
export function safeName(name: string): string {
  return name.replace(/[/\\:\0-\x1f]/g, " ").replace(/\s+/g, " ").replace(/^[. ]+/, "").trim().slice(0, 60).trim() || "Untitled";
}

/** `wanted`, or the first of "name 2", "name 3"… that doesn't exist yet. */
export function freeName(folder: string, wanted: string): string {
  const ending = extname(wanted);
  const stem = wanted.slice(0, wanted.length - ending.length);
  for (let n = 1; ; n++) {
    const path = join(folder, n === 1 ? wanted : `${stem} ${n}${ending}`);
    if (!existsSync(path)) return path;
  }
}

/** Make an empty folder for a new project, or say why not. `name` is used when only "Desktop" was said. */
export function newFolder(wanted: string, name: string, places = tidyPlaces()): { path: string } | { why: string } {
  const asked = resolve(wanted);
  const isTop = places.some((place) => resolve(place) === asked);
  // checkPlace follows links first, so a link on the Desktop can't lead somewhere else.
  const parent = checkPlace(isTop ? asked : dirname(asked), places);
  if ("why" in parent) return { why: "New projects can only go on the Desktop, in Documents or in Downloads, in a folder that exists." };
  const path = freeName(parent.path, safeName(isTop ? name : basename(asked)).replace(/\./g, "-"));
  try {
    mkdirSync(path);
    return { path };
  } catch {
    return { why: "macOS didn't let me make a folder there. Allow Mitra under System Settings, Privacy & Security, Files and Folders." };
  }
}
