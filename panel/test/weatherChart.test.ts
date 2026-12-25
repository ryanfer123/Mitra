// @vitest-environment jsdom
import { it, expect } from "vitest";
import { hourChart } from "../src/weatherChart.ts";

function chart() {
  const root = document.createElement("div");
  const show = hourChart(root);
  const hours = {temp:[4, 7, null, 8, 10], precip:[0, 20, 40], wind:[2, 9], hour:1};
  show(hours,"C","Today");
  return {root,show,hours};
}

it("shows local time, leaving gaps in the curve for unknown measurements",()=>{
  const {root}=chart();
  expect(root.querySelector(".wx-value")?.textContent).toBe("01:00 · 7°C");
  expect(root.querySelectorAll(".wx-line")).toHaveLength(2);
  expect(root.querySelector("input")?.getAttribute("aria-valuetext")).toContain("7°C");
});
it("switches to precipitation and remembers the metric across selected days",()=>{
  const {root,show,hours}=chart();
  root.querySelectorAll("button")[1]!.click();
  expect(root.querySelectorAll(".wx-bar")).toHaveLength(3);
  show({...hours,hour:0},"F","Monday");
  expect(root.querySelector(".wx-value")?.textContent).toBe("00:00 · 0%");
});
it("switches between miles and kilometres for wind",()=>{
  const {root,show,hours}=chart();
  root.querySelectorAll("button")[2]!.click();
  expect(root.querySelector(".wx-value")?.textContent).toContain("9 km/h");
  show(hours,"F","Today");
  expect(root.querySelector(".wx-value")?.textContent).toContain("9 mph");
});
it("does not display a synthetic chart when no measurements exist",()=>{
  const {root,show}=chart();
  show(undefined,"C","Friday");
  expect(root.hidden).toBe(true);
});
it("supports hourly scrubbing and labels missing samples",()=>{
  const {root}=chart();
  const slider = root.querySelector("input")!;
  slider.value="2";
  slider.dispatchEvent(new Event("input"));
  expect(slider.getAttribute("aria-valuetext")).toBe("02:00 · No data");
  expect(root.querySelector(".wx-point")?.getAttribute("visibility")).toBe("hidden");
});
it("omits missing metrics and selects the next available series",()=>{
  const {root,show,hours}=chart();
  show({...hours,temp:[],precip:[null]},"C","Friday");
  expect(root.querySelectorAll("button[hidden]")).toHaveLength(2);
  expect(root.querySelector("button[aria-pressed=true]")?.textContent).toBe("Wind");
});
