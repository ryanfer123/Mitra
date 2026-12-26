import { z } from "zod/v4";
import { defineComponent } from "../vendor/threejs-lang.mjs";
import { convert, formatMeasurement, isUnit, unitList, unitName, units, type Unit } from "../../helper/src/measurements.ts";
import { el, text } from "./cards.ts";

interface View extends Record<string, unknown> { root: HTMLElement; signature: string }

function swapIcon() {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("aria-hidden", "true");
  const arrows = document.createElementNS(ns, "path");
  arrows.setAttribute("d", "M7.5 20V4m-4 4 4-4 4 4m5-4v16m-4-4 4 4 4-4");
  svg.append(arrows);
  return svg;
}

function field(parent: HTMLElement, name: string, unit: Unit) {
  const row = el("div", "conversion-row", parent);
  const input = el("input", "conversion-value", row);
  input.type = "text";
  input.inputMode = "decimal";
  input.maxLength = 32;
  input.autocomplete = "off";
  input.spellcheck = false;
  input.setAttribute("aria-label", name + " value");
  const select = el("select", "conversion-unit", row);
  select.setAttribute("aria-label", name + " unit");
  for (const choice of unitList) {
    if (units[choice][0] !== units[unit][0]) continue;
    const label = unitName(choice);
    el("option", "", select, label[0]!.toUpperCase() + label.slice(1)).value = choice;
  }
  select.value = unit;
  return { input, select };
}

let nextStatusID = 0;
function mount(root: HTMLElement, raw: string, from: Unit, to: Unit) {
  const first = field(root, "Source", from);
  const swap = el("button", "conversion-swap", root);
  swap.type = "button";
  swap.title = "Swap units";
  swap.setAttribute("aria-label", swap.title);
  swap.append(swapIcon(), "Swap units");
  const second = field(root, "Target", to);
  const status = el("div", "conversion-status", root);
  status.id = "conversion-status-" + (++nextStatusID);
  status.setAttribute("role", "status");
  status.setAttribute("aria-atomic", "true");
  first.input.value = raw;
  let source = first;
  let target = second;

  function update(editing = false) {
    const from = source.select.value as Unit, to = target.select.value as Unit;
    const raw = source.input.value.trim().replace(/^−/, "-");
    const amount = /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?$/i.test(raw) ? Number(raw) : NaN;
    const value = convert(amount, from, to);
    target.input.value = value === undefined ? "" : formatMeasurement(value);
    for (const side of [source, target]) {
      side.input.classList.toggle("long", side.input.value.length > 9);
    }
    // Typing a minus sign, decimal point or exponent is a valid intermediate state.
    const partial = editing && /^(?:[+-]?\.?|[+-]?(?:\d+(?:\.\d*)?|\.\d+)e[+-]?)$/i.test(raw);
    const invalid = value === undefined && raw !== "" && !partial;
    source.input.placeholder = "Value";
    target.input.placeholder = "—";
    source.input.setAttribute("aria-invalid", String(invalid));
    target.input.removeAttribute("aria-invalid");
    target.input.removeAttribute("aria-describedby");
    if (invalid) source.input.setAttribute("aria-describedby", status.id);
    else source.input.removeAttribute("aria-describedby");
    status.classList.toggle("invalid", invalid);
    const limit = from === "f" ? "−459.67 °F" : from === "c" ? "−273.15 °C" : "0 K";
    status.textContent = value !== undefined ? target.input.value + " " + unitName(to, value)
      : !invalid ? "" : Number.isNaN(amount) ? "Enter a number, such as 2.5."
      : units[from][0] === "temperature" && amount < 0 ? "Enter " + limit + " or higher."
      : "Enter a smaller value.";
  }

  for (const side of [first, second]) {
    side.input.oninput = () => {
      source = side;
      target = side === first ? second : first;
      update(true);
    };
    side.input.onblur = () => {
      if (side === source) update();
    };
    side.input.onkeydown = event => {
      if (event.key !== "Enter" || event.isComposing) return;
      event.preventDefault();
      if (side === source) update();
      side.input.select();
    };
    side.select.onchange = () => {
      // Choosing the other side's unit swaps the pair, avoiding a useless 1:1 result.
      if (first.select.value === second.select.value) {
        const other = side === first ? second : first;
        other.select.value = side === first ? from : to;
      }
      from = first.select.value as Unit;
      to = second.select.value as Unit;
      update();
    };
  }
  swap.onclick = () => {
    [from, to] = [to, from];
    first.select.value = from;
    second.select.value = to;
    update();
  };
  update();
}

export const conversion = defineComponent<View>({
  name: "Conversion",
  description: "Two editable values for converting a physical quantity",
  props: z.object({ amount: z.string(), from: z.string(), to: z.string() }),
  component: {
    kind: "html",
    create: () => ({ root: el("section", "fv-tile conversion"), signature: "" }),
    dispose() {},
    node: view => view.root,
    update(view, props) {
      const signature = JSON.stringify(props);
      if (view.signature === signature) return;
      view.signature = signature;
      const { root } = view;
      root.replaceChildren();
      const from = text(props.from), to = text(props.to);
      if (!isUnit(from) || !isUnit(to) || from === to || units[from][0] !== units[to][0]) {
        root.textContent = "Choose two compatible units, such as kilometres and miles.";
        return;
      }
      root.classList.toggle("conversion-volume", units[from][0] === "volume");
      root.setAttribute("aria-label", units[from][0] + " conversion");
      mount(root, text(props.amount).slice(0, 32), from, to);
    },
  },
});
