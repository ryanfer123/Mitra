import { z } from "zod/v4";
import { defineComponent } from "../vendor/threejs-lang.mjs";
import { el } from "./cards.ts";

interface ClockView extends Record<string, unknown> {
  root: HTMLElement;
  signature: string;
  timer?: number;
}

export function formatClock(zone: string, locale = "en-GB") {
  try {
    const time = new Intl.DateTimeFormat(locale, { timeZone: zone, hour: "2-digit", minute: "2-digit", hourCycle: "h23" });
    const date = new Intl.DateTimeFormat(locale, { timeZone: zone, weekday: "short", day: "numeric", month: "short" });
    return (instant: number) => ({ time: time.format(instant), date: date.format(instant) });
  } catch { return; }
}

function offsetLabel(minutes: number, hindi: boolean) {
  const hours = Math.floor(Math.abs(minutes) / 60);
  const rest = Math.abs(minutes) % 60;
  const sign = minutes < 0 ? "−" : minutes > 0 ? "+" : "";
  const short = sign + hours + ":" + String(rest).padStart(2, "0");
  const parts = [];
  if (hours) parts.push(hours + (hindi ? (hours === 1 ? " घंटा" : " घंटे") : (hours === 1 ? " hour" : " hours")));
  if (rest) parts.push(rest + (hindi ? " मिनट" : " minutes"));
  const direction = hindi ? (minutes < 0 ? " पहले" : " बाद") : (minutes < 0 ? " earlier" : " later");
  const spoken = minutes ? parts.join(" ") + direction : (hindi ? "अभी" : "Now");
  return { short, spoken };
}

export const worldClock = defineComponent<ClockView>({
  name: "WorldClock", description: "Local time for up to four cities",
  props: z.object({ places: z.array(z.object({ city: z.string(), zone: z.string() })) }),
  component: {
    kind: "html",
    create() { return { root: el("section", "fv-tile world-clock"), signature: "" }; },
    node: view => view.root,
    dispose(view) { window.clearTimeout(view.timer); },
    update(view, p) {
      const signature = JSON.stringify(p.places);
      if (view.signature === signature) return;
      view.signature = signature;
      window.clearTimeout(view.timer);
      const { root } = view;
      root.replaceChildren();
      const hindi = /^hi(?:-|$)/i.test(navigator.language);
      root.lang = hindi ? "hi" : "en";
      const rows: { time: HTMLTimeElement; date: HTMLElement; city: string; format: NonNullable<ReturnType<typeof formatClock>> }[] = [];
      if (!Array.isArray(p.places)) return;
      for (const place of p.places.slice(0, 4)) {
        if (!place || typeof place.zone !== "string") continue;
        const format = formatClock(place.zone, hindi ? "hi-IN" : "en-GB");
        if (!format || typeof place.city !== "string" || !place.city.trim()) continue;
        const row = el("div", "clock-row", root);
        const city = el("div", "clock-location", row);
        const name = place.city.trim().slice(0, 50);
        el("div", "clock-city", city, name).dir = "auto";
        const date = el("div", "clock-date", city);
        const time = el("time", "clock-value", row);
        rows.push({ time, date, format, city: name });
      }
      if (!rows.length) {
        root.textContent = hindi ? "दूसरा शहर चुनें।" : "Time zone unavailable. Try another city.";
        return;
      }

      const controls = el("div", "clock-controls", root);
      const delta = el("span", "clock-delta", controls);
      // The slider already announces this in words, including both the day and local time.
      delta.setAttribute("aria-hidden", "true");
      const slider = el("input", "clock-offset", controls);
      slider.type = "range";
      slider.min = "-48";
      slider.max = "48";
      slider.step = "1";
      slider.value = "0";
      slider.setAttribute("aria-label", hindi ? "15 मिनट के अंतर से समय की तुलना करें" : "Compare times in 15-minute steps");
      const reset = el("button", "clock-now", controls, hindi ? "अभी" : "Now");
      reset.type = "button";
      reset.title = hindi ? "वर्तमान समय पर लौटें" : "Return to current time";
      let base = Date.now();
      const paint = () => {
        window.clearTimeout(view.timer);
        const offset = slider.valueAsNumber * 15;
        // A comparison is pinned. Reaching zero always takes a fresh sample,
        // even when this panel has been offscreen for several minutes.
        if (!offset) {
          base = Date.now();
          view.timer = window.setTimeout(() => {
            if (root.isConnected && view.signature === signature) paint();
          }, 60020 - base % 60000);
        }
        const instant = base + offset * 60000;
        const { short, spoken } = offsetLabel(offset, hindi);
        delta.textContent = short;
        delta.title = spoken;
        const summary = [spoken];
        for (const { time, date, format, city } of rows) {
          const display = format(instant);
          time.textContent = display.time;
          date.textContent = display.date;
          time.dateTime = new Date(instant).toISOString();
          summary.push(city + " " + display.time + ", " + display.date);
        }
        reset.disabled = !offset;
        slider.setAttribute("aria-valuetext", summary.join(", "));
      };
      slider.oninput = paint;
      reset.onclick = () => {
        slider.value = "0";
        paint();
        slider.focus({ preventScroll: true });
      };
      paint();
    },
  },
});
