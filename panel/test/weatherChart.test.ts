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

it("pins only intentional input and compares the same hour across days and metrics",()=>{
  const {root,show,hours}=chart();
  const slider=root.querySelector("input")!;
  slider.value="0";
  slider.dispatchEvent(new Event("input"));
  expect(root.querySelector(".wx-unpin")).not.toBeNull();
  root.querySelectorAll("button")[2]!.click();
  show({...hours,wind:[11,12]},"C","Monday");
  expect(root.querySelector(".wx-value")?.textContent).toBe("00:00 · 11 km/h");
  root.querySelector<HTMLButtonElement>(".wx-unpin")!.click();
  expect(root.querySelector(".wx-value")?.textContent).toBe("01:00 · 12 km/h");
  expect(root.querySelector(".wx-unpin")).toBeNull();
});

it("keeps a pinned hour through missing data but clears it on a new forecast",()=>{
  const {root,show,hours}=chart();
  root.querySelector("input")!.click();
  show(undefined,"C","Tuesday");
  show({...hours,hour:0,temp:[4,null]},"C","Wednesday");
  expect(root.querySelector(".wx-value")?.textContent).toBe("01:00 · No data");
  show({...hours,hour:0},"C","Today",true);
  expect(root.querySelector(".wx-unpin")).toBeNull();
  expect(root.querySelector(".wx-value")?.textContent).toBe("00:00 · 4°C");
});

it("skips unavailable metrics when moving with arrow keys",()=>{
  const {root,show,hours}=chart();
  show({...hours,precip:[]},"C","Today");
  const [temp,,wind]=root.querySelectorAll("button");
  temp!.dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowRight",bubbles:true}));
  expect(wind!.getAttribute("aria-pressed")).toBe("true");
  wind!.dispatchEvent(new KeyboardEvent("keydown",{key:"Home",bubbles:true}));
  expect(temp!.getAttribute("aria-pressed")).toBe("true");
});
