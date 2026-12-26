import { describe, expect, it } from "vitest";
import { plannerAbilities, plannerTool } from "../src/abilities/planner.ts";
import { guardAfterReading } from "../src/abilities/outside.ts";
import { runAbility, toTool } from "../src/abilities/index.ts";
import { ResultMemory } from "../src/abilities/results.ts";
import { AppActions } from "../src/actions/appActions.ts";
import { HelperMessage } from "../src/protocol.ts";

describe("direct planner selection", () => {
  it.each([
    ["Schedule a meeting on Friday at noon and remind me 20 minutes before.", "prepare_meeting"],
    ["Please schedule a review tomorrow at 4 with a reminder", "prepare_meeting"],
    ["Put lunch in my calendar and alert me ten minutes before", "prepare_meeting"],
    ["Schedule an appointment on Saturday", "add_event"],
    ["Can you add lunch to my calendar?", "add_event"],
    ["Create a note about this", "add_note"],
    ["Note this down: take my umbrella.", "add_note"],
    ["Save these ideas in Apple Notes", "add_note"],
    ["Remind me to buy stamps.", "add_reminder"],
    ["Set a reminder for my meeting", "add_reminder"],
    ["Please draft an email to Sam", "draft_email"],
    ["Write me a short email about dinner.", "draft_email"],
    ["Compose a mail with the office address", "draft_email"],
  ])("offers only the intended preview for %s", (q, name) => expect(plannerTool(q)).toBe(name));
  it.each(["Open Calendar", "Draft a reply to my Gmail thread", "Show my reminders", "Open Notes",
    "Write a poem", "How do I create a note?", "Search for tickets", "Control my Mac to open Mail",
    "Read my inbox and draft a reply", "Write an email in Gmail", "Plan two days in Mumbai",
  ])("doesn't narrow the full assistant for %s", q => expect(plannerTool(q)).toBeUndefined());
});

describe("preview workflow", () => {
  const meeting = { title: "Workshop", from: "2099-03-25T09:00", task: "Collect supplies", minutesBefore: 10 };
  async function request(name: string, input: object, question: string) {
    const sent: HelperMessage[] = [];
    const actions = new AppActions(m => {
      sent.push(HelperMessage.parse(m));
      if (m.type === "app.do") actions.answer({ type: "app.did", status: "waiting", id: m.id });
    });
    const abilities = plannerAbilities(actions);
    expect(abilities.map(toTool).find(tool => tool.name === name)?.parameters).toBeDefined();
    const words = await runAbility(abilities, { name, input }, {
      question, turnId: "user", signal: new AbortController().signal, results: new ResultMemory(),
    });
    return { sent, words };
  }

  it("returns one pending card for the pair without claiming it was saved", async () => {
    const { sent, words } = await request("prepare_meeting", meeting, "Schedule a workshop with a reminder");
    expect(sent).toMatchObject([{ type: "app.do", action: { kind: "meeting", ...meeting } }]);
    expect(words).toMatch(/^Not done yet/);
    expect(words).not.toContain("Workshop");
  });

  it.each([0, -1, 10081, 15.5, "15", null, undefined])("rejects invalid lead %s", async minutesBefore => {
    const { sent } = await request("prepare_meeting", { ...meeting, minutesBefore }, "Plan my review");
    expect(sent).toEqual([]);
  });

  it.each([
    ["Write to me@example.org.", "me@example.org", "me@example.org"],
    ["Draft an email to me+home@example.org.", "me+home@example.org", "me+home@example.org"],
    ["Write to me@example.org.", "other@example.org", undefined],
    ["Draft an email to Sam", "sam@example.org", undefined],
    ["Draft an email to Sam", undefined, undefined],
    ["Draft a message for sam@example.org.us", "sam@example.org", undefined],
  ])("only pre-fills an address in the request %s", async (question, recipient, expected) => {
    const message = { subject: "Subject", text: "Message" };
    const { sent } = await request("draft_email", { ...message, recipient }, question);
    expect(sent).toHaveLength(1);
    const first = sent[0];
    expect(first?.type === "app.do" && first.action).toEqual({ kind: "mailDraft", ...message, ...(expected ? { recipient: expected } : {}) });
  });

  it.each([{ cc: "other@example.org" }, { send: true }, { attachment: "docs" }, { subject: "Heading\nCc: spam@example.org" }])(
    "refuses extra mail operations and header injection", async extra => {
      const { sent } = await request("draft_email", { subject: "Lunch", text: "Hi", ...extra }, "Draft an email");
      expect(sent).toEqual([]);
    });
  it.each(["add_note", "add_reminder", "add_event", "prepare_meeting", "draft_email"])(
    "blocks unsolicited %s after outside text", name => {
      expect(guardAfterReading(name, {}, "Read my mail")).toMatch(/^Not done/);
    });
});
