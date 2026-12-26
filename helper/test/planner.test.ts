import { describe, expect, it } from "vitest";
import { preserveSchedule, meetingLead, plannerAbilities, plannerTool } from "../src/abilities/planner.ts";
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

describe("app-first plans", () => {
  it.each([
    ["open my calender app and add new year celebration at 11 pm on 31 december", "add_event"],
    ["Open Calendar and add dinner on Friday at seven", "add_event"],
    ["Could you open my Calendar app, then schedule a design review tomorrow at noon?", "add_event"],
    ["Launch Apple Calendar and book Friday at 10 for research, remind me 20 minutes before", "prepare_meeting"],
    ["Open calendar and add a meeting on Friday at noon and create a reminder 15 minutes before in Reminders", "prepare_meeting"],
    ["Open Notes and write a packing list", "add_note"],
    ["Open my Reminders app and add buy milk tomorrow at noon", "add_reminder"],
    ["Use my Mac to open Apple Mail and compose an email about lunch", "draft_email"],
    ["Open Mail and draft a message saying I am late", "draft_email"],
    ["Please launch Notes and save my ideas", "add_note"],
    ["Open Calendar and Notes", undefined],
    ["Don't open Notes and write a note", undefined],
    ["Open Clock and show the stopwatch", undefined],
    ["Open Notes and do not write anything", undefined],
  ])("routes %s", (q, tool) => expect(plannerTool(q)).toBe(tool));
});

describe("meeting duration and reminder lead time", () => {
  const requests = ["Schedule a review and remind me 25 minutes before", "Move it to 4:30 pm and keep the same reminder"];
  it.each([
    ["Change the location to Studio C and make it 45 minutes long", 25],
    ["Make the reminder 2 hours before", 120],
    ["Move the alert to 10 mins prior", 10],
    ["Alert me an hour before", undefined],
    ["Remove the reminder", undefined],
    ["Remind me 15 minutes before instead of 25 minutes before", undefined],
  ] as const)("handles %s", (question, expected) => {
    expect(meetingLead([...requests, question])).toBe(expected);
  });
});

describe("meeting edits", () => {
  const prior = { title: "Review", from: "2027-01-05T16:30", to: "2027-01-05T17:30", place: "Studio B" };
  const drift = { ...prior, from: "2027-01-05T16:00", to: "2027-01-05T16:45", place: "Studio C" };
  it("keeps the start and applies the requested duration", () => {
    expect(preserveSchedule(drift, prior, "Change the location to Studio C and make it 45 minutes long"))
      .toEqual({ ...prior, place: "Studio C", to: "2027-01-05T17:15" });
  });
  it("keeps an explicit reschedule", () => {
    expect(preserveSchedule(drift, prior, "Change the room and start at 4 pm")).toEqual(drift);
  });
  it("handles a duration across midnight", () => {
    expect(preserveSchedule(drift, { ...prior, from: "2027-01-05T23:45" }, "Make it 1 hour long").to)
      .toBe("2027-01-06T00:45");
  });
});
