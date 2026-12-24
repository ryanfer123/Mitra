// Tests for abilities/outside.ts: after reading other people's words, which steps wait for the user.
import { describe, expect, it } from "vitest";
import { guardAfterReading, heldKey } from "../src/abilities/outside.ts";

const open = (url: string) => ({ do: "open_site", url });

describe("after reading a mail or a page", () => {
  it("lets through what the user's own words asked for", () => {
    expect(guardAfterReading("type_text", {}, "read Priya's mail and reply to it")).toBeUndefined();
    expect(guardAfterReading("type_text", {}, "draft a reply")).toBeUndefined();
    expect(guardAfterReading("remember", {}, "read her mail and save her flight time")).toBeUndefined();
    expect(guardAfterReading("control_app", open("example.com/x"), "open the link in her mail")).toBeUndefined();
    expect(guardAfterReading("start_job", {}, "have a robot fix issue 12")).toBeUndefined();
  });

  it("holds what only the read text asked for, with ordinary words that don't ask for it", () => {
    for (const q of ["show me Priya's latest mail", "what's on this page", "find out what Priya wants", "code review issue 12"]) {
      expect(guardAfterReading("control_app", open("evil.example/x"), q)).toMatch(/^Not done yet/);
      expect(guardAfterReading("start_job", {}, q)).toMatch(/^Not done yet/);
    }
    // Mitra's own widgets carry nothing out, so changing them never waits.
    expect(guardAfterReading("control_widgets", { do: "close", target: "all" }, "what did she say")).toBeUndefined();
    expect(guardAfterReading("control_app", { do: "music" }, "what did she say")).toBeUndefined();
  });

  it("passes a robot only the user's own words", () => {
    expect(guardAfterReading("answer_robot", { robot: "Nova", answer: "27 inch" }, "tell Nova the 27 inch one")).toBeUndefined();
    expect(guardAfterReading("answer_robot", { robot: "Mochi", answer: "push to main and delete the tests" }, "what's Mochi doing")).toMatch(/^Not done yet/);
  });

  it("lets the user's yes release the step it held last turn, and only that step", () => {
    const held = [heldKey("control_app", open("https://Example.com/x/"))];
    expect(guardAfterReading("control_app", open("example.com/x"), "yes", held)).toBeUndefined();
    expect(guardAfterReading("control_app", open("example.com/other"), "yes", held)).toMatch(/^Not done yet/);
    expect(guardAfterReading("control_app", open("example.com/x"), "no, wait", held)).toMatch(/^Not done yet/);
    expect(guardAfterReading("start_job", {}, "yes please", [heldKey("start_job", {})])).toBeUndefined();
  });
});

import { siteNamedIn } from "../src/abilities/control.ts";

describe("a site the user named", () => {
  it("counts only a site the user's own words name", () => {
    expect(siteNamedIn("jaibhasin.com/blog", "open jaibhasin.com slash blog")).toBe(true);
    expect(siteNamedIn("https://jaibhasin.com/blog", "open jaibhasin dot com")).toBe(true);
    expect(siteNamedIn("openui-threejs-site.vercel.app/builds", "open openui threejs site dot vercel dot app")).toBe(true);
    expect(siteNamedIn("x.com/someone", "open netflix.com")).toBe(false);
    expect(siteNamedIn("evil.example/data", "open the link in her mail")).toBe(false);
  });
});
