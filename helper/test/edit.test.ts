import { expect, it } from "vitest";
import { colorEdit, fixMaterial } from "../src/drawing/edit.ts";
import { moleculeScene } from "../src/drawing/molecule.ts";
import { tripDays, parseDay } from "../src/drawing/trip.ts";

it("changes all equivalent atoms while leaving other parts alone",()=>{
  const lines = moleculeScene("Draw a methane molecule")!.lines;
  expect(colorEdit("Change the hydrogen atoms to orange",lines)).toHaveLength(4);
  expect(colorEdit("Make the oxygen blue",lines)).toBeUndefined();
  expect(colorEdit("Make the carbon blue and tell me why",lines)).toBeUndefined();
});

it("repairs bare hex materials only on geometry",()=>{
  expect(fixMaterial('core = Sphere(1,[0,0,0],"#00ff00")')).toBe('core = Sphere(1,[0,0,0],"paint:#00ff00")');
  expect(fixMaterial('cap = Label(core,"#00ff00")')).toBe('cap = Label(core,"#00ff00")');
});

it("leaves unrelated plans alone and rejects malformed place rows",()=>{
  expect(tripDays("Plan two days of coding")).toBe(0);
  expect(tripDays("Plan a 4-day trip to New York")).toBe(4);
  expect(parseDay("Day 1|a|b|c|d|e|f")).toBeUndefined();
  expect(parseDay("me|a|b|c|d|e|f")).toBeUndefined();
  expect(parseDay("Day 1|a|b|c|d|e|f","Tokyo")?.city).toBe("Tokyo");
});

it("keeps an English voice for English molecules and supports Hindi labels",()=>{
  expect(moleculeScene("Draw a water molecule")!.speech[0]).toContain("oxygen");
  const model = moleculeScene("Draw a water molecule in Hindi")!;
  expect(model.speech[0]).toContain("ऑक्सीजन");
  expect(model.lines.join(" ")).toContain("ऑक्सीजन");
  expect(colorEdit("Make the oxygen red",model.lines)).toHaveLength(1);
});
