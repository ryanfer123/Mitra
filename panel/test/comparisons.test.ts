// @vitest-environment jsdom
import { it, expect } from "vitest";
import { amounts, enhanceAnswers } from "../src/comparisons.ts";

it("keeps diagram controls named and lets keyboard users jump between endpoints", () => {
  const stage = document.createElement("div");
  stage.innerHTML = '<div class="oui3-paper"><div class="oui3-note">Rain</div><div class="oui3-note">River</div></div>';
  document.body.append(stage);
  try {
    enhanceAnswers(stage);
    const notes = stage.querySelectorAll<HTMLElement>(".oui3-note");
    const next = stage.querySelector<HTMLButtonElement>('[aria-label="Next label"]')!;
    expect(next.querySelector('svg[aria-hidden="true"]')).not.toBeNull();
    expect(next.title).toBe("Next label");
    notes[0]!.focus();
    notes[0]!.dispatchEvent(new KeyboardEvent("keydown", { key:"End" }));
    expect(document.activeElement).toBe(notes[1]);
    expect(stage.querySelector(".fv-reader span")!.textContent).toBe("River");
    notes[1]!.dispatchEvent(new KeyboardEvent("keydown", { key:"Home" }));
    expect(document.activeElement).toBe(notes[0]);
    expect(stage.querySelector(".fv-reader span")!.textContent).toBe("Rain");
  } finally {
    stage.remove();
  }
});

it("supports Home and End on tabs without catching browser shortcuts", () => {
  const stage = document.createElement("div");
  stage.innerHTML = '<button class="oui3-tab">One</button><button class="oui3-tab">Two</button>';
  enhanceAnswers(stage);
  const buttons = stage.querySelectorAll("button");
  let selected = 0;
  buttons.forEach((button, i) => button.onclick = () => {selected=i;});
  buttons[0]!.dispatchEvent(new KeyboardEvent("keydown", {key:"End"}));
  expect(selected).toBe(1);
  buttons[1]!.dispatchEvent(new KeyboardEvent("keydown", {key:"ArrowLeft",metaKey:true}));
  expect(selected).toBe(1);
  buttons[1]!.dispatchEvent(new KeyboardEvent("keydown", {key:"Home"}));
  expect(selected).toBe(0);
});

it.each([
  [["12 km", "6 km"], "", [12,6]],
  [["₹45", "₹90"], "", [45,90]],
  [["14", "7"], "days", [14,7]],
  [["0%", "50%"], "", [0,50]],
  [["0", "0"], "days", null],
  [["0", "2"], "", null],
  [["2", "1,024"], "bytes", null],
  [["3 m", "3 km"], "", null],
  [["-2", "6"], "degrees", null],
  [["1–2", "4"], "days", null],
  [["5", "N/A"], "days", null],
  [["8.5", "11.2"], "cm", [8.5,11.2]],
] as const)("scales only compatible amounts %j", (values,unit,expected) => {
  expect(amounts([...values], unit)).toEqual(expected);
});

it("retains fact comparisons during repeated paints and clears them for new units", () => {
  const stage = document.createElement("div");
  stage.innerHTML = '<div class="oui3-stack">' + [2,4].map(n =>
    '<div class="fv-fact"><span class="fv-fact-value">'+n+'</span><span class="fv-fact-note">days</span></div>').join("")+'</div>';
  enhanceAnswers(stage);
  stage.querySelector<HTMLElement>(".fv-fact")!.click();
  enhanceAnswers(stage);
  expect(stage.querySelectorAll(".fv-ratio")[1]?.textContent).toBe("2×");
  stage.querySelector(".fv-fact-note")!.textContent = "kilometres";
  enhanceAnswers(stage);
  expect(stage.querySelector(".scaled")).toBeNull();
});

it("preserves table row order, ignores identifiers and allows hiding a data series", () => {
  const stage = document.createElement("div");
  stage.innerHTML = '<table class="oui3-table"><thead><tr><th>Item</th><th>Year</th><th>Weight (kg)</th></tr></thead><tbody><tr><td>B</td><td>2025</td><td>2</td></tr><tr><td>A</td><td>2000</td><td>1</td></tr></tbody></table>';
  enhanceAnswers(stage);
  expect(stage.querySelectorAll("button")).toHaveLength(1);
  expect(stage.querySelectorAll("td.scaled")).toHaveLength(2);
  stage.querySelector("button")!.click();
  expect(stage.querySelector("td.scaled")).toBeNull();
  expect(stage.querySelector("td")?.textContent).toBe("B");
});

it("restores nested fact controls after an in-place repaint without duplicating captions",()=>{
  const stage=document.createElement("div");
  stage.innerHTML='<div class="oui3-card-body">'+[2,6].map(n=>'<div class="fv-fact"><span class="fv-fact-value">'+n+' km</span></div>').join("")+'</div>';
  enhanceAnswers(stage);
  stage.querySelector(".fv-ratio")!.remove();
  enhanceAnswers(stage);
  stage.querySelector<HTMLElement>(".fv-fact")!.click();
  expect([...stage.querySelectorAll(".fv-ratio")].map(el=>el.textContent)).toEqual(["Reference","3×"]);
});

it("avoids ratios between arbitrary temperature baselines and translated years",()=>{
  expect(amounts(["20°C","40°C"])).toBeNull();
  const stage=document.createElement("div");
  stage.innerHTML='<table class="oui3-table"><thead><tr><th>नाम</th><th>वर्ष</th><th>तापमान</th></tr></thead><tbody><tr><td>A</td><td>2020</td><td>4</td></tr><tr><td>B</td><td>2021</td><td>8</td></tr></tbody></table>';
  enhanceAnswers(stage);
  expect(stage.querySelector("th button")).toBeNull();
});

it("allows scrolling wide columns by keyboard without consuming events from nested controls",()=>{
  const stage=document.createElement("div");
  stage.innerHTML='<div class="oui3-table-wrap"><table class="oui3-table"><thead><tr><th>A</th><th>B</th><th>C</th><th>D</th><th>E</th></tr></thead><tbody><tr><td><button>Open</button></td></tr></tbody></table></div>';
  const wrap=stage.firstElementChild!;
  Object.defineProperties(wrap,{scrollWidth:{value:600},clientWidth:{value:300}});
  enhanceAnswers(stage);
  expect(stage.querySelector("table")!.classList.contains("fv-wide")).toBe(true);
  for(const selector of ["tbody tr","td button"]) stage.querySelector(selector)!.dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowRight",bubbles:true}));
  expect(wrap.scrollLeft).toBe(100);
});
