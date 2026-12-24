// Tests for saving a robot's findings as a real Word document, in a made-up home folder.
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, join } from "node:path";
import { describe, expect, it } from "vitest";
import { saveDocument, toHtml } from "../src/robots/document.ts";

const markdown = `# Cars\n\nGet the **Kodiaq** for ₹36.99 lakh.\n\n- Roomy\n- AWD\n\n| Car | Price |\n| --- | --- |\n| Kodiaq | 36.99 |\n| X1 | 49.90 |`;

describe("documents", () => {
  it("turns headings, lists, bold and tables into a page", () => {
    const html = toHtml(markdown);
    expect(html).toContain("<h1>Cars</h1>");
    expect(html).toContain("<b>Kodiaq</b>");
    expect(html).toContain("<ul><li>Roomy</li><li>AWD</li></ul>");
    expect(html).toContain("<tr><th>Car</th><th>Price</th></tr><tr><td>Kodiaq</td><td>36.99</td></tr><tr><td>X1</td><td>49.90</td></tr>");
  });

  it("never lets text from a web page become a live tag or another kind of link", () => {
    const html = toHtml('<script>alert(1)</script> <img src="http://x/y"> [go](javascript:alert(1)) [ok](https://example.com/?a="b)');
    expect(html).not.toMatch(/<script|<img|href="javascript/);
    expect(html).toContain('href="https://example.com/?a=&quot;b"');
  });

  // Word documents are made with macOS's own textutil, so this one runs only on a Mac. The
  // Linux checks still test how the page is built, above, and which folders are allowed, below.
  it.skipIf(process.platform !== "darwin")("saves a Word document with its sources, and never replaces one", async () => {
    const desktop = join(mkdtempSync(join(tmpdir(), "home-")), "Desktop");
    mkdirSync(desktop);
    const input = { folder: desktop, name: "Cars: India/2026", markdown, sources: [{ title: "Autocar", url: "https://example.com/a" }] };
    const first = await saveDocument(input, [desktop]);
    const second = await saveDocument(input, [desktop]);
    if (!("path" in first) || !("path" in second)) throw new Error("not saved");
    expect([basename(first.path), basename(second.path)]).toEqual(["Cars India 2026.docx", "Cars India 2026 2.docx"]);
    const text = execFileSync("/usr/bin/textutil", ["-convert", "txt", "-stdout", first.path], { encoding: "utf8" });
    expect(text).toContain("Get the Kodiaq for ₹36.99 lakh.");
    expect(text).toContain("Autocar");
  });

  it("refuses a folder outside the Desktop, Documents and Downloads", async () => {
    expect(await saveDocument({ folder: tmpdir(), name: "x", markdown, sources: [] }, ["/nowhere"])).toHaveProperty("why");
  });
});
