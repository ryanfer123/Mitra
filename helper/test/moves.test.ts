// Tests for robots/moves.ts, in made-up folders: nothing is ever replaced or deleted, and Undo puts
// back what it can.
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, symlinkSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { checkPlace, checkPlan, cleanFolderName, doMoves, listLoose, undoMoves } from "../src/robots/moves.ts";

const HOUR_AGO = new Date(Date.now() - 3_600_000);

/** A made-up home with a Desktop full of files, all an hour old unless said otherwise. */
function home(files: string[] = [], folders: string[] = []) {
  const root = mkdtempSync(join(tmpdir(), "home-"));
  const desktop = join(root, "Desktop");
  mkdirSync(desktop);
  for (const name of folders) mkdirSync(join(desktop, name), { recursive: true });
  for (const name of files) {
    writeFileSync(join(desktop, name), `contents of ${name}`);
    utimesSync(join(desktop, name), HOUR_AGO, HOUR_AGO);
  }
  const jobs = mkdtempSync(join(tmpdir(), "job-"));
  return { root, desktop, journal: join(jobs, "moves.jsonl"), places: ["Desktop", "Downloads", "Documents"].map((d) => join(root, d)) };
}

describe("which files count as loose", () => {
  it("leaves folders, apps, hidden files, links, downloads in progress and fresh files alone", () => {
    const h = home(["a.png", ".hidden", "movie.mp4.crdownload", "report.pdf"], ["Projects", "Thing.app"]);
    writeFileSync(join(h.desktop, "fresh.png"), "just made");
    symlinkSync(join(h.desktop, "a.png"), join(h.desktop, "link.png"));
    const { files, folders } = listLoose(h.desktop);
    expect(files.map((f) => f.name)).toEqual(["a.png", "report.pdf"]);
    expect(files.map((f) => f.kind)).toEqual(["screenshot or image", "PDF"]);
    expect(folders).toEqual(["Projects"]);
  });
});

describe("where it may tidy", () => {
  it("the Desktop, Downloads, Documents and folders inside them, after following links", () => {
    const h = home([], ["Notes"]);
    expect(checkPlace(h.desktop, h.places)).toEqual({ path: expect.stringMatching(/Desktop$/) });
    expect(checkPlace(join(h.desktop, "Notes"), h.places)).toEqual({ path: expect.stringMatching(/Notes$/) });
    expect(checkPlace(h.root, h.places)).toEqual({ why: expect.stringContaining("only tidy") });
    symlinkSync(h.root, join(h.desktop, "sneaky"));
    expect(checkPlace(join(h.desktop, "sneaky"), h.places)).toEqual({ why: expect.stringContaining("only tidy") });
    expect(checkPlace(join(h.root, "Downloads"), h.places)).toEqual({ why: "That folder wasn't found." });
  });
});

describe("checking the AI's plan", () => {
  it("drops made-up numbers, files named twice, unsafe names, and folders that are really files", () => {
    const h = home(["a.png", "b.png", "c.pdf", "Notes"]);
    const { files } = listLoose(h.desktop);
    const moves = checkPlan(
      [
        { folder: "../Shots", files: [1, 2, 99] },
        { folder: "shots", files: [2, 3] }, // the same folder in other capitals, and 2 again
        { folder: "Notes", files: [4] }, // "Notes" is a file here
        { folder: "  ", files: [3] },
      ],
      files,
      h.desktop,
    );
    expect(moves).toEqual([
      { name: "a.png", folder: "Shots" },
      { name: "b.png", folder: "Shots" },
      { name: "c.pdf", folder: "Shots" },
    ]);
  });

  it("reuses a folder that exists in other capitals", () => {
    const h = home(["a.png"], ["Screenshots"]);
    expect(checkPlan([{ folder: "screenshots", files: [1] }], listLoose(h.desktop).files, h.desktop)).toEqual([{ name: "a.png", folder: "Screenshots" }]);
  });

  it("cleans names: no slashes, colons or leading dots, 40 characters at most, Hindi and emoji kept", () => {
    expect(cleanFolderName("../a/b:c")).toBe("a b c");
    expect(cleanFolderName(".hidden")).toBe("hidden");
    expect(cleanFolderName("नोट्स 📚")).toBe("नोट्स 📚");
    expect([...cleanFolderName("x".repeat(80))].length).toBe(40);
  });
});

describe("moving and undoing", () => {
  it("never replaces a file with the same name, in any capitals", () => {
    const h = home(["Report.pdf"], ["PDFs"]);
    writeFileSync(join(h.desktop, "PDFs", "report.PDF"), "older one");
    expect(doMoves(h.desktop, [{ name: "Report.pdf", folder: "PDFs" }], h.journal)).toEqual({ moved: 1, skipped: 0 });
    expect(readdirSync(join(h.desktop, "PDFs")).sort()).toEqual(["Report 2.pdf", "report.PDF"]);
    expect(readFileSync(join(h.desktop, "PDFs", "report.PDF"), "utf8")).toBe("older one");
  });

  it("puts everything back and removes only the empty folders it made", () => {
    const h = home(["a.png", "b.pdf"], ["Old"]);
    doMoves(h.desktop, [{ name: "a.png", folder: "Shots" }, { name: "b.pdf", folder: "Old" }], h.journal);
    expect(existsSync(join(h.desktop, "a.png"))).toBe(false);
    expect(undoMoves(h.journal)).toEqual({ back: 2, left: [] });
    expect(readdirSync(h.desktop).sort()).toEqual(["Old", "a.png", "b.pdf"]);
  });

  it("removes a folder it made even after Finder left a .DS_Store in it", () => {
    const h = home(["a.png"]);
    doMoves(h.desktop, [{ name: "a.png", folder: "Screenshots" }], h.journal);
    writeFileSync(join(h.desktop, "Screenshots", ".DS_Store"), "finder");
    expect(undoMoves(h.journal)).toEqual({ back: 1, left: [] });
    expect(readdirSync(h.desktop)).toEqual(["a.png"]);
  });

  it("doesn't replace a broken link that now sits where the file was", () => {
    const h = home(["a.png"]);
    doMoves(h.desktop, [{ name: "a.png", folder: "Screenshots" }], h.journal);
    symlinkSync(join(h.root, "nowhere"), join(h.desktop, "a.png"));
    expect(undoMoves(h.journal)).toEqual({ back: 0, left: ["a.png"] });
    expect(readdirSync(join(h.desktop, "Screenshots"))).toEqual(["a.png"]);
  });

  it("skips a file it can't move and keeps going, so the rest can still be undone", () => {
    const long = `${"x".repeat(250)}.png`; // 254 bytes: with " 2" added it is too long for the disk
    const h = home([long, "b.png"]);
    mkdirSync(join(h.desktop, "Pics"));
    writeFileSync(join(h.desktop, "Pics", long), "already there");
    expect(doMoves(h.desktop, [{ name: long, folder: "Pics" }, { name: "b.png", folder: "Pics" }], h.journal)).toEqual({ moved: 1, skipped: 1 });
    expect(undoMoves(h.journal)).toEqual({ back: 1, left: [] });
  });

  it("skips a file that went away, and leaves one whose old place is taken now", () => {
    const h = home(["a.png", "b.png", "c.png"]);
    doMoves(h.desktop, [{ name: "a.png", folder: "S" }, { name: "gone.png", folder: "S" }, { name: "b.png", folder: "S" }], h.journal);
    writeFileSync(join(h.desktop, "b.png"), "a new file the user made"); // b's old place is taken
    const undone = undoMoves(h.journal);
    expect(undone).toEqual({ back: 1, left: ["b.png"] });
    expect(readFileSync(join(h.desktop, "b.png"), "utf8")).toBe("a new file the user made");
    expect(readdirSync(join(h.desktop, "S"))).toEqual(["b.png"]); // still there, and the folder stays
  });

  it("can undo after a crash halfway, from what the journal says", () => {
    const h = home(["a.png", "b.png"]);
    doMoves(h.desktop, [{ name: "a.png", folder: "S" }], h.journal);
    writeFileSync(h.journal, readFileSync(h.journal, "utf8") + JSON.stringify({ from: join(h.desktop, "b.png"), to: join(h.desktop, "S", "b.png") }) + "\n{\"cut sh");
    // b was about to move when the crash came, so it never left. A half-written last line is skipped.
    expect(undoMoves(h.journal)).toEqual({ back: 1, left: [] });
    expect(readdirSync(h.desktop).sort()).toEqual(["a.png", "b.png"]);
  });
});
