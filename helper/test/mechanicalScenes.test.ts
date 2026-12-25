import { expect, it } from "vitest";
import { colorEdit } from "../src/drawing/edit.ts";
import { motorMotion, motorScene } from "../src/drawing/motor.ts";
import { orbitScene } from "../src/drawing/orbit.ts";

it("routes the spoken orbit demo to the rotating Moon with a fixed track and direction arrow", () => {
  const scene = orbitScene("Show me how the Moon orbits Earth, in Hindi.")!;
  expect(scene.speech[0]).toContain("चाँद");
  expect(scene.lines[0]).toContain("orbitPath, travel, lunarOrbit");
  expect(scene.lines).toContainEqual(expect.stringMatching(/^travel = Arrow3D/));
  const orbit = scene.lines.find(s => s.startsWith("lunarOrbit ="))!;
  for (const part of ["moon","mare","crater","basin","pit"]) expect(orbit).toContain(part);
  expect(orbitScene("Show how the moon orbits Earth and compare its speed to Mars")).toBeUndefined();
});

it("rotates the shaft with the magnets and keeps recoloring independent of speed controls", () => {
  const lines = motorScene("Show me a 3D electric motor")!.lines;
  const moving = motorMotion("Reverse the motor", lines)!;
  expect(moving).toHaveLength(1);
  expect(moving[0]).toContain("spindle, shaft, driveKey");
  expect(moving[0]).toContain("spin:-2.5");
  expect(moving[0]).not.toContain("bearing");
  expect(motorMotion("Stop", lines)?.[0]).toContain("spin:0,");
  expect(colorEdit("Make the shaft blue", lines)).toEqual([
    expect.stringMatching(/^shaft = Cyl\(.*paint:#3284FF/),
  ]);
  expect(colorEdit("Make the stator red", lines)).toHaveLength(2);
});
