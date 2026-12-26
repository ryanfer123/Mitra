import { actionIcon } from "./icons.ts";

// Keep the renderer's row order intact. Voice and pen references depend on it.
function valueOf(node: Element, selector: string) {
  return node.querySelector(selector)?.textContent?.trim() ?? "";
}

// Accept only unambiguous values, with matching units. Never interpret a year,
// a range, or a localized thousands separator as a fractional measurement.
export function amounts(values: string[], unit = ""): number[] | null {
  if (values.length < 2) return null;
  const numbers: number[] = [];
  let common: string | undefined;
  for (const value of values) {
    const m = /^([₹$€£]?)\s*(\d+(?:\.\d+)?)\s*(%|°[CF]|km|cm|m|kg|g|ms|s|h|GB|MB|kWh|mph|km\/h|days?|hours?|minutes?)?$/.exec(value.trim());
    if (!m) return null;
    const suffix = m[3] ?? "";
    // A zero on Celsius or Fahrenheit is arbitrary. A ratio would mislead.
    if (suffix.startsWith("°") || /°[CF]|temperature|तापमान/i.test(unit)) return null;
    const key = m[1] + suffix;
    if (common !== undefined && common !== key) return null;
    if (!key && !unit) return null;
    common = key;
    const number = Number(m[2]);
    if (!Number.isFinite(number) || !Number.isSafeInteger(Math.trunc(number))) return null;
    numbers.push(number);
  }
  return numbers.some(n => n > 0) ? numbers : null;
}

function factGroup(group: HTMLElement) {
  const facts = [...group.querySelectorAll<HTMLElement>(":scope > .fv-fact")];
  const labels = facts.map(f => valueOf(f, ".fv-fact-label"));
  const notes = facts.map(f => valueOf(f, ".fv-fact-note"));
  const values = facts.map(f => valueOf(f, ".fv-fact-value"));
  const signature = JSON.stringify([labels,notes,values]);
  if (group.dataset.facts === signature && facts.every(f => f.dataset.bound && (!f.classList.contains("scaled") || f.querySelector(".fv-ratio")))) return;
  group.dataset.facts = signature;
  const data = amounts(values, notes.every(note => note === notes[0]) ? notes[0] : "");
  const max = data ? Math.max(...data) : 0;
  function compare(index: number) {
    const base = data?.[index];
    const active = base && !facts[index]!.classList.contains("baseline");
    facts.forEach((fact,i) => {
      const selected = !!active && index === i;
      fact.classList.toggle("baseline",selected);
      if (fact.hasAttribute("role")) fact.setAttribute("aria-pressed",String(selected));
      const output = fact.querySelector<HTMLElement>(".fv-ratio")!;
      output.hidden = !active;
      output.textContent = !active ? "" : selected ? "Reference" :
        (data![i]! / base).toLocaleString(undefined,{maximumSignificantDigits:3}) + "×";
    });
  }
  facts.forEach((fact,i) => {
    fact.dataset.bound = "true";
    fact.onclick = fact.onkeydown = null;
    for (const attr of ["role","aria-label","aria-pressed","tabindex","title"]) fact.removeAttribute(attr);
    fact.classList.remove("baseline","scaled");
    fact.querySelector(".fv-ratio")?.remove();
    if (!data) return;
    const ratio = document.createElement("span");
    ratio.className = "fv-ratio";
    ratio.hidden = true;
    ratio.setAttribute("aria-live","polite");
    fact.append(ratio);
    fact.style.setProperty("--share",String(data[i]! / max));
    fact.classList.add("scaled");
    if (data[i] === 0) return;
    fact.tabIndex = 0;
    fact.title = "Compare against " + labels[i];
    fact.setAttribute("role","button");
    fact.setAttribute("aria-pressed","false");
    fact.setAttribute("aria-label",[fact.title,values[i],notes[i]].join(" "));
    fact.onclick = () => compare(i);
    fact.onkeydown = event => {
      if (event.key === "Enter" || event.key === " ") { event.preventDefault(); compare(i); }
    };
  });
}

function enhanceTable(table: HTMLTableElement) {
  const headers = [...(table.tHead?.rows[0]?.cells ?? [])];
  const rows = [...(table.tBodies[0]?.rows ?? [])];
  table.classList.toggle("fv-wide",headers.length>=5);
  table.style.setProperty("--fv-columns",String(headers.length));
  const columns = headers.map((header,i) => i && header.textContent?.trim() && !/^(year|rank|date|id|code|zip|phone|वर्ष|साल|तारीख|दिनांक|क्रमांक)$/i.test(header.textContent.trim()) ?
    amounts(rows.map(row => row.cells[i]?.textContent?.trim() ?? ""),header.textContent) : null);
  const signature = JSON.stringify([headers.map(h => h.textContent),columns]);
  if (table.dataset.signature === signature && rows.every(row => row.hasAttribute("tabindex")) &&
    headers.every((h,i) => !columns[i] || h.querySelector("button"))) return;
  table.dataset.signature = signature;
  let active = -1;
  function select(index: number) {
    active = active === index ? -1 : index;
    headers.forEach((h,i) => {
      h.querySelector("button")?.setAttribute("aria-pressed", String(active === i));
      const column = columns[i];
      const peak = column ? Math.max(...column) : 0;
      rows.forEach((row,j) => {
        const cell = row.cells[i];
        if (!cell) return;
        cell.classList.toggle("scaled",i === active);
        if (column) cell.style.setProperty("--share",String(column[j]! / peak));
      });
    });
  }
  rows.forEach((row,i) => {
    row.tabIndex = 0;
    row.onkeydown = e => {
      if (e.target !== row) return;
      const wrap=table.closest<HTMLElement>(".oui3-table-wrap");
      if ((e.key==="ArrowLeft" || e.key==="ArrowRight") && wrap && wrap.scrollWidth>wrap.clientWidth) {
        e.preventDefault();
        wrap.scrollLeft+=(e.key==="ArrowRight"?1:-1)*Math.max(50,Math.floor(wrap.clientWidth/3));
        return;
      }
      if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
      e.preventDefault();
      rows[i + (e.key === "ArrowDown" ? 1 : -1)]?.focus();
    };
    row.onclick = event => {
      if (event.target instanceof Element && !event.target.closest("button,a,input,select,[role=button]")) row.focus({preventScroll:true});
    };
  });
  headers.forEach((header,i) => {
    const label = header.textContent ?? "";
    if (!columns[i]) {
      if (header.querySelector("button")) header.textContent = label;
      return;
    }
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = label;
    button.title = "Compare " + label;
    button.onclick = () => select(i);
    header.replaceChildren(button);
  });
  select(columns.findIndex(Boolean));
}

export function enhanceAnswers(stage: HTMLElement) {
  for (const group of stage.querySelectorAll<HTMLElement>(":is(.oui3-stack,.oui3-card-body,.oui3-tab-panel):has(> .fv-fact)")) factGroup(group);
  stage.querySelectorAll<HTMLTableElement>("table.oui3-table").forEach(enhanceTable);
  stage.querySelectorAll<HTMLElement>(".oui3-paper").forEach(diagramReader);
  for (const title of stage.querySelectorAll<HTMLElement>(".oui3-card-title")) {
    const body = title.nextElementSibling;
    if (!(body instanceof HTMLElement) || !title.textContent?.trim() || !body.childElementCount || title.querySelector("button")) continue;
    const toggle = document.createElement("button");
    toggle.type = "button";
    toggle.textContent = title.textContent;
    body.hidden = false;
    toggle.setAttribute("aria-expanded","true");
    toggle.onclick = () => {
      body.hidden = !body.hidden;
      toggle.setAttribute("aria-expanded", String(!body.hidden));
    };
    title.replaceChildren(toggle);
  }
  for (const tab of stage.querySelectorAll<HTMLButtonElement>(".oui3-tab")) {
    tab.onkeydown = event => {
      if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey ||
          !["ArrowRight","ArrowLeft","Home","End"].includes(event.key)) return;
      const buttons = [...tab.parentElement!.querySelectorAll<HTMLButtonElement>(".oui3-tab")];
      const next = event.key === "Home" ? buttons[0] : event.key === "End" ? buttons.at(-1) :
        buttons[(buttons.indexOf(tab) + (event.key === "ArrowRight" ? 1 : -1) + buttons.length) % buttons.length];
      event.preventDefault();
      next?.focus();
      next?.click();
    };
  }
}

// Keep the text legible even when a sketch scales down into a narrow tile.
function diagramReader(paper: HTMLElement) {
  const nodes = [...paper.querySelectorAll<HTMLElement>(".oui3-node-text, .oui3-note")];
  const previous=nodes.findIndex(node=>node.classList.contains("reading"));
  paper.querySelector(".fv-reader")?.remove();
  if (!nodes.length) return;
  const bar = document.createElement("div");
  bar.className = "fv-reader";
  const title = document.createElement("span");
  title.setAttribute("aria-live","polite");
  const position = document.createElement("span");
  let index = -1;
  function show(i: number) {
    index = (i + nodes.length) % nodes.length;
    nodes.forEach((n,j) => n.classList.toggle("reading", j === index));
    const node = nodes[index]!;
    const lines = [...node.querySelectorAll("tspan")];
    title.textContent = lines.length > 1 ? lines.map(line => line.textContent?.trim()).join(" ") : node.textContent;
    position.textContent = (index + 1) + " / " + nodes.length;
  }
  bar.append(title,position);
  for (const dir of [-1,1]) {
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-label",dir > 0 ? "Next label" : "Previous label");
    button.title = button.getAttribute("aria-label")!;
    button.append(actionIcon(dir > 0 ? "chevron" : "previous"));
    button.onclick = () => show(index + dir);
    if (nodes.length > 1) bar.append(button);
  }
  nodes.forEach((block,i) => {
    block.tabIndex = 0;
    block.setAttribute("role","button");
    block.onclick = () => { block.focus(); show(i); };
    block.onfocus = () => show(i);
    block.onkeydown = e => {
      if (e.metaKey || e.altKey || e.ctrlKey || e.shiftKey) return;
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        show(i);
      } else if (e.key === "Home" || e.key === "End") {
        e.preventDefault();
        nodes[e.key === "Home" ? 0 : nodes.length - 1]!.focus();
      } else if (e.key === "ArrowRight" || e.key === "ArrowLeft") {
        e.preventDefault();
        show(i + (e.key === "ArrowRight" ? 1 : -1));
        nodes[index]!.focus();
      }
    };
  });
  paper.append(bar);
  show(Math.max(0,previous));
}
