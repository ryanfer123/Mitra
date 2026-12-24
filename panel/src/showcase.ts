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
import { timeIcon } from "./icons.ts";

const MAX_STOPS = 4; // side by side in one row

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
  description: "One key number or short fact as a big colourful tile. Several stand side by side.",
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
  title: HTMLElement;
  about: HTMLElement;
  stops: HTMLElement;
  credit: HTMLElement;
  slots: Slot[];
  /** The stops now on the page, as text. They are only rebuilt when they really change. */
  shown: string;
}

/** One stop: a photo (or a coloured tile) with its time of day and name on it, and a tip below. */
function buildStop(stop: Record<string, unknown>): { root: HTMLElement; slot: Slot } {
  const slot = newSlot();
  const root = el("div", "fv-stop");
  slot.root = root;
  const picture = el("div", "fv-stop-picture", root);
  const when = text(stop.when);
  picture.append(timeIcon(when, 46, "fv-stop-art")); // seen only while there is no photo
  slot.img.className = "fv-photo";
  picture.append(slot.img);
  if (when) {
    const chip = el("span", "fv-stop-when", picture);
    chip.append(timeIcon(when, 13), document.createTextNode(when));
  }
  const pin = num(stop.pin);
  if (pin !== null) el("span", "fv-pin fv-stop-pin", picture, String(pin));
  el("div", "fv-stop-name", picture, text(stop.title));
  if (text(stop.tip)) el("div", "fv-stop-tip", root, text(stop.tip));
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
      return {
        root, badge, title: el("h3", "fv-day-title", words), about: el("p", "fv-day-about", words),
        stops: el("div", "fv-stops", root), credit: el("div", "fv-credit", root, "Photos from Wikipedia"), slots: [], shown: "",
      };
    },
    update(inst, p, ctx) {
      const day = num(p.day) ?? 1;
      inst.root.dataset.color = String((Math.max(1, Math.round(day)) - 1) % 5); // every day its own colour
      setLine(inst.badge, String(day));
      setLine(inst.title, text(p.title));
      setLine(inst.about, text(p.about));
      const stops = (Array.isArray(p.stops) ? p.stops : []).filter((s) => s && typeof s === "object").slice(0, MAX_STOPS);
      const shown = JSON.stringify(stops);
      // Each stop can be pointed at by the pen as `day1.1`, `day1.2` ...
      inst.stops.querySelectorAll<HTMLElement>(":scope > .fv-stop").forEach((stop, i) => {
        const name = partName(ctx, i + 1);
        if (name) stop.setAttribute("data-anchor", name);
      });
      if (shown === inst.shown) return;
      inst.shown = shown;
      inst.slots.forEach(untrack);
      const built = stops.map((stop) => buildStop(stop as Record<string, unknown>));
      inst.slots = built.map(({ slot }) => slot);
      built.forEach(({ root }, i) => {
        const name = partName(ctx, i + 1);
        if (name) root.setAttribute("data-anchor", name);
      });
      inst.stops.replaceChildren(...built.map(({ root }) => root));
    },
    dispose: (inst) => inst.slots.forEach(untrack),
    node: (inst) => inst.root,
  },
});

export const showcaseComponents: Component[] = [Day, Fact];
