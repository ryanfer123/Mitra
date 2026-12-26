import { z } from "zod/v4";

const readings = z.array(z.number().nullable()).max(24);
export const forecastHours = z.object({
  temp: readings,
  precip: readings,
  wind: readings,
  hour: z.number().int().min(0).max(23),
});
const metrics = ["temp", "precip", "wind"] as const;
type Metric = (typeof metrics)[number];
const names = { temp: "Temperature", precip: "Precipitation", wind: "Wind" };
const clock = (i: number) => String(i).padStart(2, "0") + ":00";

/** Move within one forecast row without tabbing through every day or selecting hidden metrics. */
export function forecastKeys(group: HTMLElement) {
  group.addEventListener("keydown", event => {
    if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey ||
        !(event.target instanceof HTMLButtonElement)) return;
    const choices = [...group.querySelectorAll<HTMLButtonElement>("button:not([hidden])")];
    const index = choices.indexOf(event.target);
    if (index < 0) return;
    let next: number;
    switch (event.key) {
      case "ArrowLeft": next = index - 1; break;
      case "ArrowRight": next = index + 1; break;
      case "Home": next = 0; break;
      case "End": next = choices.length - 1; break;
      default: return;
    }
    event.preventDefault();
    const target = choices[next];
    if (!target) return;
    target.focus();
    // Clicking an already-selected day would revert to current conditions.
    if (target.getAttribute("aria-pressed") !== "true") target.click();
  });
}

function svg<K extends keyof SVGElementTagNameMap>(parent: Element, name: K, attrs: Record<string, string | number>) {
  const element = document.createElementNS("http://www.w3.org/2000/svg",name);
  for (const [k,v] of Object.entries(attrs)) element.setAttribute(k,String(v));
  parent.append(element);
  return element;
}

/** A chart uses only the supplied local-hour samples. Missing hours break the line. */
export function hourChart(root: HTMLElement) {
  let selected: Metric = "temp";
  let pinned: number | undefined;
  const tabs = document.createElement("div");
  tabs.className = "wx-choices";
  tabs.setAttribute("role","group");
  tabs.setAttribute("aria-label","Hourly forecast");
  forecastKeys(tabs);
  const buttons = metrics.map(metric => {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = names[metric];
    tabs.append(button);
    return button;
  });
  const plot = document.createElement("div");
  plot.className = "wx-plot";
  root.append(tabs,plot);
  return (data: unknown, unit: string, day: string, reset = false) => {
    if (reset) pinned = undefined;
    const result = forecastHours.safeParse(data);
    const hourly = result.success ? result.data : undefined;
    const available = metrics.filter(key => hourly?.[key].some(v => v != null));
    root.hidden = !available.length;
    if (!hourly || !available.length) return;
    const defaultHour = hourly.hour;
    let hour = pinned ?? defaultHour;
    const suffix = {temp:"°"+unit,precip:"%",wind:unit==="F" ? " mph" : " km/h"};
    function draw(key: Metric) {
      if (!hourly) return;
      selected = key;
      const values = hourly[key];
      const known = values.filter((v): v is number => v !== null);
      const low = key==="temp" ? Math.min(...known)-1 : 0;
      const high = key==="precip" ? 100 : Math.max(...known)+1;
      const x = (i: number) => 14 + i*332/23;
      const y = (v: number) => 76 - (v-low)*56/(high-low);
      buttons.forEach((button,i)=>{
        const metric = metrics[i]!;
        button.hidden = !available.includes(metric);
        button.setAttribute("aria-pressed",String(metric===key));
        button.onclick = () => { if (metric!==selected) draw(metric); };
      });
      plot.replaceChildren();
      plot.dataset.metric = key;
      const graph = svg(plot,"svg",{viewBox:"0 0 360 80",preserveAspectRatio:"none","aria-hidden":"true"});
      for (const row of [20,48,76]) svg(graph,"line",{x1:14,x2:346,y1:row,y2:row,class:"wx-rule"});
      let section: string[] = [];
      const flush = (end: number) => {
        const begin = end+1-section.length;
        if (section.length===1) svg(graph,"rect",{x:x(begin)-2.5,y:y(values[begin]!)-2.5,width:5,height:5,fill:"currentColor"});
        if (section.length>1) {
          const d = "M"+section.join(" L");
          svg(graph,"path",{class:"wx-fill", d:d+" L"+x(end)+" 76 L"+x(begin)+" 76Z"});
          svg(graph,"path",{class:"wx-line",d,pathLength:1});
        }
        section=[];
      };
      for(let i=0;i<24;i++){
        const v=values[i];
        if(v==null) { flush(i-1); continue; }
        if(key==="precip") svg(graph,"rect",{x:x(i)-4,y:y(v),width:8,height:Math.max(1,76-y(v)),class:"wx-bar"});
        else section.push(x(i)+" "+y(v));
      }
      flush(23);
      const rule = svg(graph,"line",{y1:16,y2:76,class:"wx-guide"});
      const point = svg(graph,"rect",{width:9,height:9,class:"wx-point"});
      const hours = document.createElement("div");
      hours.className = "wx-hours";
      hours.setAttribute("aria-hidden","true");
      for (const i of [0, 6, 12, 18, 23]) {
        const label=document.createElement("span");
        label.textContent=clock(i);
        label.style.left=x(i)/3.6+"%";
        hours.append(label);
      }
      const readout = document.createElement("span");
      readout.className="wx-value";
      readout.setAttribute("aria-hidden","true");
      const scrub = document.createElement("input");
      scrub.type="range";
      scrub.min="0";
      scrub.max="23";
      scrub.setAttribute("aria-label",day+" "+names[key]+" by local hour");
      scrub.title = "Click or use arrow keys to compare this hour across days";
      plot.append(hours,readout,scrub);
      const release = document.createElement("button");
      release.type = "button";
      release.className = "wx-unpin";
      release.textContent = "Unpin hour";
      release.onclick = () => {
        pinned = undefined;
        show(defaultHour);
        scrub.focus();
      };
      function show(i:number){
        hour = i;
        const value=values[i];
        const label=clock(i)+" "+(value==null?"No data":value+suffix[key]);
        const measurement=document.createElement("span");
        measurement.className="fv-secondary-part";
        measurement.textContent=value==null?"No data":value+suffix[key];
        readout.replaceChildren(clock(i)+" ",measurement);
        readout.style.setProperty("--hour-position", x(i)/3.6+"%");
        scrub.value=String(i);
        scrub.setAttribute("aria-valuetext",label);
        if (pinned !== undefined) {
          release.classList.toggle("wx-at-start", i >= 12);
          if (!release.parentElement) plot.append(release);
        } else release.remove();
        rule.setAttribute("x1",String(x(i)));
        rule.setAttribute("x2",String(x(i)));
        point.setAttribute("visibility",value==null?"hidden":"visible");
        point.setAttribute("x",String(x(i)-4.5));
        point.setAttribute("y",String(y(value??low)-4.5));
      }
      // Hover is temporary. A click on the currently previewed value generates
      // no input event, so handle click as well as drag and keyboard input.
      scrub.oninput = scrub.onclick = () => {
        pinned = scrub.valueAsNumber;
        show(pinned);
      };
      scrub.onpointermove=e=>{
        if(pinned !== undefined || e.pointerType!=="mouse" || e.buttons) return;
        const bounds=graph.getBoundingClientRect();
        show(Math.max(0,Math.min(23,Math.round(((e.clientX-bounds.left)*360/bounds.width-14)*23/332))));
      };
      show(hour);
    }
    draw(available.includes(selected)?selected:available[0]!);
  };
}
