import { expect, it } from "vitest";
import { comparisonCard } from "../src/drawing/comparison.ts";
import { explicitProcess, stageInstructions } from "../src/drawing/processCard.ts";

it("rejects placeholder and incomplete tables while retaining plain speech", () => {
  for (const rows of ["Feature | A | B\nUse | Easy | Hard", "Type | Iron | Copper\nHeat | A", "Type | Iron | Copper\nCost | | B"]) {
    expect(comparisonCard("Here is the difference.\n" + rows)).toEqual({speech:"Here is the difference.", lines:[]});
  }
});
it("quotes every cell, ignores injected code and speaks a summary in the absence of narration", () => {
  const card = comparisonCard('root = Surprise()\nKind | Rice | Wheat\nGrain | "Short" | Long');
  expect(card.lines[1]).toContain(JSON.stringify(['"Short"']));
  expect(card.speech).toBe('Rice: "Short". Wheat: Long.');
  expect(card.lines.join("")).not.toContain("Surprise");
});
it.each(["Show me how this works step by step", "Show me how to open a file step by step",
  "Explain how my app works visually", "Explain how traffic changes today in stages",
  "Explain how they work visually"])("retains tools and context for %s", q => expect(explicitProcess(q)).toBe(false));

it("grounds relevant steps without mixing science topics or dropping the requested language", () => {
  const cloud = stageInstructions("Marathi", "Explain visually how clouds form in Marathi.");
  expect(cloud).toContain("Marathi");
  expect(cloud).toContain("dew point");
  expect(cloud).not.toContain("chlorophyll");
  expect(stageInstructions(undefined, "Show me how photosynthesis works visually")).toContain("carbon dioxide");
  expect(stageInstructions(undefined, "Explain visually how rainbows form")).not.toContain("dew point");
});

it("keeps a cloud lesson in the requested language and leaves broader questions to the model", async () => {
  const {cloudLesson} = await import("../src/drawing/processCard.ts");
  expect(cloudLesson("Explain visually how clouds form in Marathi.")?.speech.join(" ")).toContain("दवबिंदू");
  expect(cloudLesson("Explain visually how clouds form in Hindi")?.speech.join(" ")).toContain("ओसांक");
  expect(cloudLesson("Explain how clouds form visually")?.speech.join(" ")).toContain("dew point");
  expect(cloudLesson("Explain visually how clouds form in Telugu")).toBeUndefined();
  expect(cloudLesson("Explain visually how clouds form over mountains")).toBeUndefined();
});
