/**
 * Moving the user's files safely, for the tidying robot: which files count as loose, checking a plan,
 * moving with a journal, and putting everything back.
 *
 * Where it fits: robots/files.ts asks the AI for a plan of folders and file numbers, then calls these.
 * Nothing here ever deletes a file or replaces one. The only thing ever removed is a folder that the
 * robot made itself, and only when it is empty again after an undo.
 *
 *   listLoose(folder)  ──▶ numbered files ──▶ the AI groups numbers into folders
 *   checkPlan(plan)    ──▶ moves, with anything invalid dropped (made-up numbers, bad names, twice)
 *   doMoves(moves)     ──▶ each move is written to the journal BEFORE it happens
 *   undoMoves(journal) ──▶ the journal backwards: what can go back goes back, the rest is named
 */
import { appendFileSync, existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, realpathSync, renameSync, rmdirSync, unlinkSync } from "node:fs";
import { homedir } from "node:os";
import { basename, extname, join, sep } from "node:path";

/** Files still being downloaded. Moving them would break the download. */
const UNFINISHED = new Set([".download", ".crdownload", ".part", ".partial", ".opdownload"]);
/** A file changed this recently may still be being written, such as a screenshot or an export. */
const SETTLING_MS = 60_000;
/** At most this many files go into one plan. The rest are left alone and counted. */
export const MOST_FILES = 300;

export interface Loose {
  number: number;
  name: string;
  /** What kind of file, from its extension, such as "image" or "PDF". */
  kind: string;
  bytes: number;
  changed: Date;
}

export interface Move {
  name: string;
  /** The folder it goes into, inside the folder being tidied. Made if it doesn't exist. */
  folder: string;
}

type Entry = { made: string } | { from: string; to: string };

/** The folders a robot may tidy: Desktop, Downloads and Documents, and folders inside them. */
export function tidyPlaces(home = homedir()): string[] {
  return ["Desktop", "Downloads", "Documents"].map((name) => join(home, name));
}

/**
 * The real folder to tidy, or why not. Links are followed first, so a link on the Desktop can't lead
 * into the home folder, the Library or another disk.
 */
export function checkPlace(wanted: string, places = tidyPlaces()): { path: string } | { why: string } {
  let path: string;
  try {
    path = realpathSync(wanted);
    if (!lstatSync(path).isDirectory()) return { why: "That isn't a folder." };
  } catch {
    return { why: "That folder wasn't found." };
  }
  const inside = places.some((place) => {
    let root: string;
    try {
      root = realpathSync(place);
    } catch {
      return false;
    }
    return path === root || path.startsWith(root + sep);
  });
  return inside ? { path } : { why: "I can only tidy the Desktop, Downloads and Documents, and folders inside them." };
}

/** Loose files only: no folders, apps, links, hidden files, downloads in progress, or files still changing. */
export function listLoose(folder: string, now = Date.now()): { files: Loose[]; leftOut: number; folders: string[] } {
  const files: Loose[] = [];
  const folders: string[] = [];
  let leftOut = 0;
  for (const name of readdirSync(folder).sort((a, b) => a.localeCompare(b))) {
    if (name.startsWith(".")) continue;
    let info;
    try {
      info = lstatSync(join(folder, name));
    } catch {
      continue;
    }
    if (info.isDirectory()) {
      if (isPlainFolder(join(folder, name))) folders.push(name);
      continue;
    }
    if (!info.isFile() || UNFINISHED.has(extname(name).toLowerCase()) || now - info.mtimeMs < SETTLING_MS) continue;
    if (files.length >= MOST_FILES) {
      leftOut++;
      continue;
    }
    files.push({ number: files.length + 1, name, kind: kindOf(name), bytes: info.size, changed: info.mtime });
  }
  return { files, leftOut, folders };
}

/** A folder name the AI chose, made safe: no slashes or colons, no dot in front, 40 characters at most. */
export function cleanFolderName(name: string): string {
  return [...name.replace(/[/\\:\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().replace(/^[.\s]+/, "")]
    .slice(0, 40)
    .join("")
    .trim();
}

/**
 * Turn the AI's plan into moves. Numbers that aren't on the list, a file named twice, an empty or
 * unsafe folder name, and a "folder" that is really a file are all dropped. Names that differ only in
 * capitals mean the same folder, because a Mac's disk treats them as one.
 */
export function checkPlan(plan: { folder: string; files: number[] }[], loose: Loose[], folder: string): Move[] {
  const byNumber = new Map(loose.map((file) => [file.number, file]));
  const taken = new Set<number>();
  const chosen = new Map<string, string>(); // lower case → the spelling used first
  const moves: Move[] = [];
  for (const group of plan) {
    let name = cleanFolderName(group.folder);
    if (!name || name === "..") continue;
    name = chosen.get(name.toLowerCase()) ?? existing(folder, name) ?? name;
    const target = join(folder, name);
    if (existsSync(target) && !isPlainFolder(target)) continue;
    chosen.set(name.toLowerCase(), name);
    for (const number of group.files) {
      const file = byNumber.get(number);
      if (!file || taken.has(number)) continue;
      taken.add(number);
      moves.push({ name: file.name, folder: name });
    }
  }
  return moves;
}

/**
 * Move the files. Each move is written to the journal before it happens, so a crash halfway still
 * leaves a full record to undo. A name that is taken becomes "name 2.ext". A file that changed or
 * went away since the plan is skipped.
 */
export function doMoves(folder: string, moves: Move[], journal: string, signal?: AbortSignal, progress?: (done: number) => void): { moved: number; skipped: number } {
  let moved = 0;
  let skipped = 0;
  for (const move of moves) {
    if (signal?.aborted) break;
    const from = join(folder, move.name);
    const into = join(folder, move.folder);
    try {
      if (!lstatSync(from).isFile()) throw new Error("not a file");
    } catch {
      skipped++;
      continue;
    }
    if (!existsSync(into)) {
      write(journal, { made: into });
      try {
        mkdirSync(into);
      } catch {
        skipped++;
        continue;
      }
    } else if (!isPlainFolder(into)) {
      skipped++;
      continue;
    }
    const to = freeName(into, move.name);
    write(journal, { from, to });
    // Checked again right before the move, so nothing is ever replaced.
    if (existsSync(to)) {
      skipped++;
      continue;
    }
    try {
      renameSync(from, to);
    } catch {
      // A name too long once " 2" is added, or no permission: skip it, so the moves already made
      // stay undoable instead of the whole job failing.
      skipped++;
      continue;
    }
    moved++;
    progress?.(moved);
  }
  return { moved, skipped };
}

/**
 * Put everything back, newest move first. A file that is gone, or whose old place is taken now, stays
 * where it is and is named. Folders the robot made are removed only if they are empty again.
 */
export function undoMoves(journal: string): { back: number; left: string[] } {
  const entries = readJournal(journal).reverse();
  let back = 0;
  const left: string[] = [];
  for (const entry of entries) {
    if ("made" in entry) {
      try {
        // Finder drops its own .DS_Store into a folder it showed. That alone doesn't count as
        // the user's, so a folder holding only it is removed too.
        const inside = readdirSync(entry.made);
        if (inside.length === 1 && inside[0] === ".DS_Store") unlinkSync(join(entry.made, ".DS_Store"));
        rmdirSync(entry.made); // only ever succeeds on an empty folder
      } catch {
        // Not empty (the user put something there, or Finder left its own file), or gone: leave it.
      }
      continue;
    }
    if (!existsSync(entry.to)) {
      // Never moved (the crash came first), or the user moved it since. Either way, nothing to do,
      // unless it is still in its old place, which means it simply never left.
      if (!existsSync(entry.from)) left.push(basename(entry.from));
      continue;
    }
    // lstat, not exists: a broken link now in the old place still takes it, and must not be replaced.
    if (present(entry.from)) {
      left.push(basename(entry.from));
      continue;
    }
    try {
      renameSync(entry.to, entry.from);
      back++;
    } catch {
      left.push(basename(entry.from));
    }
  }
  return { back, left };
}

/** The moves in a journal, for a summary. */
export function readJournal(journal: string): Entry[] {
  if (!existsSync(journal)) return [];
  return readFileSync(journal, "utf8")
    .split("\n")
    .filter(Boolean)
    .flatMap((line) => {
      try {
        const entry = JSON.parse(line) as Entry;
        return "made" in entry || ("from" in entry && "to" in entry) ? [entry] : [];
      } catch {
        return []; // a line cut short by a crash
      }
    });
}

function write(journal: string, entry: Entry): void {
  appendFileSync(journal, JSON.stringify(entry) + "\n", { mode: 0o600 });
}

/** A folder that already exists with the same name in other capitals. */
function present(path: string): boolean {
  try {
    lstatSync(path);
    return true;
  } catch {
    return false;
  }
}

/**
 * A folder files may go into: a real folder, not an app or a document package (Essay.rtfd,
 * Talk.key, Photos Library.photoslibrary, all folders on disk with an extension) and not a code
 * project (it has .git).
 */
function isPlainFolder(path: string): boolean {
  try {
    if (!lstatSync(path).isDirectory()) return false;
  } catch {
    return false;
  }
  if (/\.[A-Za-z][A-Za-z0-9]{1,14}$/.test(basename(path))) return false;
  return !existsSync(join(path, ".git"));
}

function existing(folder: string, name: string): string | undefined {
  try {
    return readdirSync(folder).find((n) => n.toLowerCase() === name.toLowerCase() && lstatSync(join(folder, n)).isDirectory());
  } catch {
    return undefined;
  }
}

/** "Report.pdf", or "Report 2.pdf" if that is taken, and so on. Capitals don't make a name free. */
function freeName(folder: string, name: string): string {
  const taken = new Set(readdirSync(folder).map((n) => n.toLowerCase()));
  const ext = extname(name);
  const stem = name.slice(0, name.length - ext.length);
  let candidate = name;
  for (let n = 2; taken.has(candidate.toLowerCase()); n++) candidate = `${stem} ${n}${ext}`;
  return join(folder, candidate);
}

const KINDS: [string, string[]][] = [
  ["screenshot or image", ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "bmp", "svg"]],
  ["PDF", ["pdf"]],
  ["document", ["doc", "docx", "pages", "txt", "md", "rtf", "odt"]],
  ["spreadsheet", ["xls", "xlsx", "csv", "numbers"]],
  ["slides", ["ppt", "pptx", "key"]],
  ["video", ["mp4", "mov", "mkv", "avi", "webm"]],
  ["audio", ["mp3", "wav", "m4a", "aac", "flac"]],
  ["installer or archive", ["dmg", "pkg", "zip", "rar", "7z", "tar", "gz"]],
  ["code", ["js", "ts", "py", "swift", "json", "html", "css", "sh", "ipynb", "cpp", "c", "java"]],
];

function kindOf(name: string): string {
  const ext = extname(name).slice(1).toLowerCase();
  return KINDS.find(([, list]) => list.includes(ext))?.[0] ?? (ext ? `.${ext} file` : "file");
}
