// showcase.ts: the two cards the AI may fill in itself: Day (one day of a trip) and Fact (one big number).
// Fits in: src/library.ts adds them to the picture language next to the ready cards of cards.ts.
//
//   f = Fact("Input", "$2.50", "per million tokens")
//   d = Day(1, "Higashiyama", "Old lanes and lanterns", [{place: 4, when: "Morning", tip: "Go early"}, {title: "Gion", when: "Evening"}])
//
// In a Day, the helper adds each place's real name and its pin on the map, and sends its photo like the
// photo of any other card. A stop without a photo gets a coloured tile, so a day never looks empty.

import { z } from "zod/v4";
import { defineComponent, type Component } from "../vendor/threejs-lang.mjs";
import { el, makeClickable, newSlot, num, setLine, text, track, untrack, type Slot } from "./cards.ts";
import { partName } from "./anchors.ts";
import { stopArt } from "./landscape.ts";
import { timeIcon } from "./icons.ts";

const MAX_STOPS = 4;

// ---------- Fact ----------

interface FactParts extends Record<string, unknown> {
  root: HTMLElement;
  label: HTMLElement;
  value: HTMLElement;
  note: HTMLElement;
}

export const Fact = defineComponent<FactParts>({
  name: "Fact",
  props: z.object({ label: z.string(), value: z.union([z.string(), z.number()]), note: z.string().nullish() }),
  description: "One key number or short fact as a prominent value. Several stand side by side.",
  component: {
    kind: "html",
    create() {
      const root = el("div", "fv-tile fv-fact");
      return { root, label: el("div", "fv-fact-label", root), value: el("div", "fv-fact-value", root), note: el("div", "fv-fact-note", root) };
    },
    update(inst, p) {
      setLine(inst.label, text(p.label));
      setLine(inst.value, text(p.value));
      inst.value.classList.toggle("fv-long", text(p.value).length > 9); // smaller letters, so it fits
      setLine(inst.note, text(p.note));
    },
    dispose() {},
    node: (inst) => inst.root,
  },
});

// ---------- Day ----------

interface DayParts extends Record<string, unknown> {
  root: HTMLElement;
  badge: HTMLElement;
  tips: HTMLButtonElement;
  title: HTMLElement;
  about: HTMLElement;
  stops: HTMLElement;
  credit: HTMLElement;
  slots: Slot[];
  resetProgress: () => void;
  /** The stops now on the page, as text. They are only rebuilt when they really change. */
  shown: string;
}

/** One stop: a photo or time-of-day vignette alongside the schedule and tip. */
function buildStop(stop: Record<string, unknown>, index: number): { root: HTMLElement; slot: Slot } {
  const slot = newSlot();
  const root = el("div", "fv-stop");
  slot.root = root;
  const when = text(stop.when);
  const pin = num(stop.pin);
  const rail = el("div","fv-stop-rail",root);
  if (pin !== null) el("span","fv-pin fv-stop-pin",rail,String(pin));
  else rail.append(timeIcon(when, 20, "fv-stop-art"));
  const words = el("div","fv-stop-words",root);
  if (when) el("div","fv-stop-when",words,when);
  el("div","fv-stop-name",words,text(stop.title));
  if (text(stop.tip)) el("div","fv-stop-tip",words,text(stop.tip));
  slot.img.className = "fv-photo";
  const preview = el("div","fv-stop-preview",root);
  preview.append(stopArt(when,index),slot.img);
  const number = num(stop.place);
  if (number !== null) makeClickable(root, slot); // opens directions, like a Place card
  track(slot, number);
  return { root, slot };
}

export const Day = defineComponent<DayParts>({
  name: "Day",
  props: z.object({
    day: z.number(),
    title: z.string(),
    about: z.string().nullish(),
    stops: z
      .array(
        z.object({
          place: z.number().nullish(),
          title: z.string().nullish(),
          when: z.string().nullish(),
          tip: z.string().nullish(),
          pin: z.number().nullish(),
        }),
      )
      .nullish(),
  }),
  description: "One day of a trip: its number, a title, a short line about it, and up to 4 stops with photos.",
  component: {
    kind: "html",
    create() {
      const root = el("section", "fv-tile fv-trip-day");
      const head = el("div", "fv-day-head", root);
      const badge = el("span", "fv-day-badge", head);
      const words = el("div", "fv-day-words", head);
      const tips = el("button", "fv-toggle-tips", head, "Hide tips");
      tips.type = "button";
      tips.setAttribute("aria-expanded", "true");
      tips.onclick = () => {
        const compact = root.classList.toggle("is-compact");
        tips.setAttribute("aria-expanded", String(!compact));
        tips.textContent = compact ? "Show tips" : "Hide tips";
      };
      const stops = el("div", "fv-stops", root);
      // Session-only checklist. Keep these controls outside the links that open Maps.
      const tracker = el("div", "fv-day-progress", root);
      const count = el("span", "fv-day-count", tracker);
      count.setAttribute("role", "status");
      const rail = el("div", "fv-day-track", tracker);
      rail.setAttribute("aria-hidden", "true");
      const undo = el("button", "fv-day-undo", tracker, "Undo");
      const next = el("button", "fv-day-next", tracker, "Mark visited");
      next.type = undo.type = "button";
      function progress(done: number) {
        const rows = Array.from(stops.children);
        tracker.hidden = !rows.length;
        rows.forEach((row, index) => row.classList.toggle("is-visited", index < done));
        count.textContent = done + " of " + rows.length + " visited";
        rail.style.setProperty("--fraction", String(done / (rows.length || 1)));
        const place = rows[done]?.querySelector(".fv-stop-name")?.textContent || "stop " + (done + 1);
        next.setAttribute("aria-label", next.title = "Mark " + place + " visited");
        next.hidden = done === rows.length;
        undo.hidden = done === 0;
        next.onclick = () => {
          progress(done + 1);
          if (next.hidden) undo.focus();
        };
        undo.onclick = () => {
          progress(done - 1);
          if (undo.hidden) next.focus();
        };
      }
      return {
        root, badge, tips, title: el("h3", "fv-day-title", words), about: el("p", "fv-day-about", words),
        stops, resetProgress: () => progress(0),
        credit: el("div", "fv-credit", root, "Photos from Wikipedia"), slots: [], shown: "",
      };
    },
    update(inst, p, ctx) {
      const day = num(p.day) ?? 1;
      inst.badge.setAttribute("aria-label","Day "+day);
      setLine(inst.badge, String(day));
      setLine(inst.title, text(p.title));
      setLine(inst.about, text(p.about));
      const stops = (Array.isArray(p.stops) ? p.stops : []).filter((s) => s && typeof s === "object").slice(0, MAX_STOPS);
      const shown = JSON.stringify([day, stops]);
      // Each stop can be pointed at by the pen as `day1.1`, `day1.2` ...
      inst.stops.querySelectorAll<HTMLElement>(":scope > .fv-stop").forEach((stop, i) => {
        const name = partName(ctx, i + 1);
        if (name) stop.setAttribute("data-anchor", name);
      });
      if (shown === inst.shown) return;
      inst.shown = shown;
      inst.slots.forEach(untrack);
      const built = stops.map((stop,i) => buildStop(stop as Record<string, unknown>,i));
      inst.slots = built.map(({ slot }) => slot);
      built.forEach(({ root }, i) => {
        const name = partName(ctx, i + 1);
        if (name) root.setAttribute("data-anchor", name);
      });
      inst.stops.replaceChildren(...built.map(({ root }) => root));
      inst.resetProgress();
      inst.tips.hidden = !inst.stops.querySelector(".fv-stop-tip");
    },
    dispose: (inst) => inst.slots.forEach(untrack),
    node: (inst) => inst.root,
  },
});

export const showcaseComponents: Component[] = [Day, Fact];
