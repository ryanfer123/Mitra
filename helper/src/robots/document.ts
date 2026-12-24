/**
 * Saves a robot's findings as a Word document, with nothing to install: the robot writes simple
 * Markdown, this file turns it into a page, and macOS's own `textutil` turns the page into .docx.
 *
 *   "# Cars\n- **Kodiaq** …" ──toHtml()──▶ <h1>Cars</h1><ul>… ──textutil──▶ Desktop/Cars in India.docx
 *
 * Where it fits: robots/research.ts calls saveDocument() when the user asked for a file. The text may
 * repeat words from web pages, so every character is escaped first: it can never become a live tag.
 */
import { execFile } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { checkPlace, tidyPlaces } from "./moves.ts";
import { freeName, safeName } from "./newPlace.ts";

const escape = (text: string) => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

/** Bold, italics and web links inside one line. The line is escaped before any tag is added. */
function inline(text: string): string {
  return escape(text)
    .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, '<a href="$2">$1</a>')
    .replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
    .replace(/(^|\W)\*([^*\s][^*]*)\*(?=\W|$)/g, "$1<i>$2</i>")
    .replace(/`([^`]+)`/g, "$1");
}

const cells = (row: string) => row.trim().replace(/^\||\|$/g, "").split("|").map((cell) => inline(cell.trim()));

/** Headings, paragraphs, lists and tables: the parts of Markdown a report needs. */
export function toHtml(markdown: string): string {
  const out: string[] = [];
  const lines = markdown.replace(/\r/g, "").split("\n");
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]!.trim();
    if (!line || /^([-*_])\1{2,}$/.test(line)) continue;
    const heading = /^(#{1,4})\s+(.*)$/.exec(line);
    if (heading) {
      out.push(`<h${heading[1]!.length}>${inline(heading[2]!)}</h${heading[1]!.length}>`);
    } else if (line.startsWith("|") && /^\|?[\s:|-]+$/.test(lines[i + 1]?.trim() ?? "-x")) {
      const rows = [`<tr>${cells(line).map((c) => `<th>${c}</th>`).join("")}</tr>`];
      for (i++; lines[i + 1]?.trim().startsWith("|"); i++) rows.push(`<tr>${cells(lines[i + 1]!).map((c) => `<td>${c}</td>`).join("")}</tr>`);
      out.push(`<table border="1" cellspacing="0" cellpadding="6">${rows.join("")}</table>`);
    } else if (/^([-*•]|\d+[.)])\s+/.test(line)) {
      const tag = /^\d/.test(line) ? "ol" : "ul";
      const mark = tag === "ol" ? /^\d+[.)]\s+/ : /^[-*•]\s+/;
      const items = [line.replace(mark, "")];
      while (mark.test(lines[i + 1]?.trim() ?? "")) items.push(lines[++i]!.trim().replace(mark, ""));
      out.push(`<${tag}>${items.map((item) => `<li>${inline(item)}</li>`).join("")}</${tag}>`);
    } else {
      out.push(`<p>${inline(line)}</p>`);
    }
  }
  return out.join("\n");
}

/** Save the document and give its path, or say why that didn't work. Never replaces a file. */
export async function saveDocument(
  input: { folder: string; name: string; markdown: string; sources: { title: string; url: string }[] },
  places = tidyPlaces(),
): Promise<{ path: string } | { why: string }> {
  const folder = checkPlace(input.folder, places);
  if ("why" in folder) return { why: "I can only save on the Desktop, in Documents or in Downloads." };
  // A document that starts without a heading gets the job's name as its title.
  const title = /^\s*#\s/.test(input.markdown) ? "" : `<h1>${escape(input.name)}</h1>`;
  const sources = input.sources.length
    ? `<h2>Sources</h2><ul>${input.sources.map((s) => `<li><a href="${escape(s.url)}">${escape(s.title)}</a></li>`).join("")}</ul>`
    : "";
  const page = `<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{font-family:Helvetica;font-size:12pt}</style></head><body>${title}${toHtml(input.markdown)}${sources}</body></html>`;
  const work = mkdtempSync(join(tmpdir(), "mitra-doc-"));
  try {
    const html = join(work, "page.html");
    writeFileSync(html, page, { mode: 0o600 });
    const path = freeName(folder.path, `${safeName(input.name).replace(/\./g, " ")}.docx`);
    // -noload: never fetch anything the page mentions.
    await new Promise<void>((done, failed) =>
      execFile("/usr/bin/textutil", ["-noload", "-convert", "docx", "-output", path, html], { timeout: 30_000 }, (error) => (error ? failed(error) : done())),
    );
    return { path };
  } catch {
    return { why: "macOS didn't let me save the document there." };
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}
