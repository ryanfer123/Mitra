import {expect,it} from "vitest";
import {clockCard} from "../src/drawing/clock.ts";

it.each([["Mumbai","5:30 AM"],["Kathmandu","5:45 AM"],["Tokyo","9:00 AM"],["London","12:00 AM"],["New York","7:00 PM"],["Sydney","11:00 AM"],["Vancouver","4:00 PM"],["Singapore","8:00 AM"],["Berlin","1:00 AM"],["Dubai","4:00 AM"]])("resolves local time in %s",(city,expected)=>{
  const result=clockCard("What time is it in "+city+" right now?",new Date("2026-01-01T00:00:00Z"));
  expect(result?.speech.replace(/\s/g," ")).toContain(expected);
  expect(result?.lines[1]).toContain("WorldClock");
});
it("uses daylight saving rules and preserves spoken city order",()=>{
  const card=clockCard("Compare times in London, Mumbai and New York.",new Date("2026-07-01T00:00:00Z"));
  expect(card?.speech.replace(/\s/g," ")).toBe("It’s 1:00 AM in London. It’s 5:30 AM in Mumbai. It’s 8:00 PM in New York.");
});
it.each(["What time is it in Paris tomorrow?", "Time in London and Neverland","Time in Paris, Paris","Time in Dubai, Delhi, Rome, Tokyo, London", "Time in London and set an alarm", "Book a train to Mumbai", "Tell me the time in my clipboard"])("defers %s",q=>expect(clockCard(q)).toBeUndefined());
