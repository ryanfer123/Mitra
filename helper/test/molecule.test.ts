import { expect, it } from "vitest";
import { moleculeScene } from "../src/drawing/molecule.ts";

it.each([["water",104.5,2],["carbon dioxide",180,4],["methane",109.47,4]] as const)(
  "constructs %s with the intended bond angles and endpoints", (name, angle, count) => {
    const lines = moleculeScene("Show a 3D "+name+" molecule.")!.lines;
    const coords = lines.filter(l=>l.startsWith("atom")).map(l=>JSON.parse(l.match(/\[.*?\]/)![0]) as number[]);
    for (const [i,a] of coords.entries()) for(const b of coords.slice(i+1)){
      const dot = a.reduce((v,x,k)=>v+x*b[k]!,0);
      expect(Math.acos(Math.min(1,Math.max(-1,dot/2.25)))*180/Math.PI).toBeCloseTo(angle,1);
    }
    const bonds = lines.filter(l=>l.includes("Tube("));
    expect(bonds.length).toBe(count);
    for (const line of bonds) {
      const [start,end] = JSON.parse(line.match(/\[\[.*?\]\]/)![0]) as [number[],number[]];
      expect(Math.hypot(...start)).toBeLessThan(0.52);
      expect(coords.some(atom=>Math.hypot(...atom.map((x,i)=>x-end[i]!)) < 0.32)).toBe(true);
    }
  });
it("leaves water cycles and edits to the general model", () => {
  expect(moleculeScene("Draw a 3D water cycle")).toBeUndefined();
  expect(moleculeScene("Turn the water molecule green")).toBeUndefined();
});
it.each([
  ["H₂O", "104.5°", "जल"], ["CO2", "180°", "कार्बन डाइऑक्साइड"], ["CH₄", "109.5°", "मीथेन"],
])("shows the %s angle inside the 3D model with a translated title", (formula, angle, title) => {
  const lines = moleculeScene("Draw a 3D model of "+formula+" with the bond angle in Hindi.")!.lines;
  expect(lines[0]).toContain(title+" · "+angle);
  expect(lines[0]).toContain("angle");
  const arc = lines.find(line=>line.startsWith("angle = Torus("))!;
  expect(Number(arc.match(/arc:([\d.]+)/)![1])).toBeCloseTo(parseFloat(angle), 1);
});
