// sanitize.test.ts: checks that the AI cannot choose the panel's background or height.
import { describe, expect, it } from "vitest";
import { cleanStatement, attachLabels } from "../src/sanitize.ts";

describe("cleanStatement", () => {
  it("leaves ordinary statements alone", () => {
    expect(cleanStatement("fan = Cyl(0.2, 0.5, [0, 0, 0], \"paint:#fff\")")).toBe("fan = Cyl(0.2, 0.5, [0, 0, 0], \"paint:#fff\")");
    expect(cleanStatement('fig = Figure("Fan", [a, b])')).toBe('fig = Figure("Fan", [a, b])');
  });

  it("removes background and height from the Figure's options but keeps the rest", () => {
    expect(cleanStatement('fig = Figure("Fan", [a], {height: 900, background: "#000", tilt: 20})')).toBe(
      'fig = Figure("Fan", [a], {tilt: 20})',
    );
  });

  it("drops the whole options object when nothing is left", () => {
    expect(cleanStatement('fig = Figure("Fan", [a], {height: 540, background: "rgb(1, 2, 3)"})')).toBe('fig = Figure("Fan", [a])');
  });

  it("does not touch words inside the title", () => {
    expect(cleanStatement('fig = Figure("height: 5 cm, background: red", [a], {height: 1})')).toBe(
      'fig = Figure("height: 5 cm, background: red", [a])',
    );
  });

  it("does not touch other components that happen to have a height option", () => {
    expect(cleanStatement("a = Box([1, 1, 1], [0, 0, 0], \"paint:#fff\", {height: 3})")).toBe(
      "a = Box([1, 1, 1], [0, 0, 0], \"paint:#fff\", {height: 3})",
    );
  });

  it("also removes quoted keys", () => {
    expect(cleanStatement(`fig = Figure("t", [x], {"background": "#000", 'height': 9, tilt: 10})`)).toBe(
      'fig = Figure("t", [x], {tilt: 10})',
    );
  });

  it("takes the background out of an options object written as its own statement", () => {
    expect(cleanStatement('opts = {background: "#000", tilt: 20}')).toBe("opts = {tilt: 20}");
    expect(cleanStatement('opts = {"background": "#111"}')).toBe("opts = {}");
  });

  it("leaves a Paper's height in a bare options object", () => {
    expect(cleanStatement("size = {width: 600, height: 400}")).toBe("size = {width: 600, height: 400}");
    expect(cleanStatement("size = { width: 600 }")).toBe("size = { width: 600 }");
  });

  it("does not take a key whose name only ends in background", () => {
    expect(cleanStatement("fig = Figure(\"t\", [x], {mybackground: 1})")).toBe("fig = Figure(\"t\", [x], {mybackground: 1})");
  });
});

it("connects orphaned labels only to referenced parts in a single figure",()=>{
  const scene = 'root = Figure("Motor [A]", [coil, shaft])\ncoil = Cyl(1,2)\na = Label(coil, "Coil")\nb = Label(missing, "Other")';
  const fixed = scene.replace("[coil, shaft]", "[coil, shaft, a]");
  expect(attachLabels(scene)).toBe(fixed);
  expect(attachLabels(fixed)).toBe(fixed);
  const multiple = scene + '\nother = Figure("Detail", [coil])';
  expect(attachLabels(multiple)).toBe(multiple);
});
