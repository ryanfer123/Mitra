/**
 * The ability to get the weather now and for the next week.
 *
 * Where it fits: one of the abilities in index.ts. weather/openMeteo.ts gets the numbers from
 * Open-Meteo, which is free for personal use and needs no key.
 */
import { z } from "zod";
import { ServiceError } from "../errors.ts";
import type { createOpenMeteo, Weather } from "../weather/openMeteo.ts";
import type { Ability } from "./types.ts";

const input = z.object({
  place: z
    .string()
    .trim()
    .max(100)
    .optional()
    .describe("City name in English, such as Kyoto. Leave it out for where the user lives"),
});

const NO_CITY = "You don't know where the user lives. Ask which city they mean. They can also save their city in Mitra's Settings.";
const NO_MATCH = "There is no place with that name. Ask the user which city they mean.";

type Period = "today" | "tomorrow" | "week";

/** Only self-contained English requests. Leave comparisons, travel advice and follow-ups to chat. */
export function forecastRequest(question: string): { place?: string; period: Period } | undefined {
  if (question.length > 160 || /[\r\n]/.test(question) || !/\b(?:weather|forecast)\b/i.test(question)) return;
  const request = question.trim().replace(/[.!?]+$/, "").replace(/,?\s+please$/i, "")
    .replace(/\s+/g, " ").replace(/^(?:hey )?mitra,? /i, "").replace(/^please /i, "")
    .replace(/^(?:can|could|would) you /i, "")
    .replace(/^(?:show(?: me)?|(?:give|tell) me|check|look up|how(?:['’]s| is)|what(?:['’]s| is)) /i, "");
  const match = /^(?:the )?(?:(weekly|(?:7|seven)[ -]day|current) )?(?:weather(?: forecast)?|forecast)(?: like)?(?: (.+))?$/i.exec(request);
  if (!match) return;
  let rest = match[2] ?? "";
  const period = /^(?:for )?(today|right now|now|tomorrow|this week|(?:the )?next (?:7|seven) days)\b/i.exec(rest)
    ?? /(?:,? )(?:for )?(today|right now|now|tomorrow|this week|(?:the )?next (?:7|seven) days)$/i.exec(rest);
  if (period && match[1]) return;
  if (period) rest = rest.replace(period[0], "").trim();
  const when = (period?.[1] ?? match[1] ?? "today").toLowerCase();
  const range: Period = when === "tomorrow" ? "tomorrow" : /week|seven|7/.test(when) ? "week" : "today";
  if (!rest) return { period: range };
  const place = /^(?:in|for|at) (.+)$/i.exec(rest)?.[1];
  if (!place || place.length > 80 || place.split(" ").length > 4 || !/^\p{Script=Latin}[\p{Script=Latin}\p{M}'’ .-]+$/u.test(place)) return;
  if (/\b(?:and|or|in|for|with|on|at|near|to|from|like|my|me|your|this|that|there|here|it|our|its|their|same|other|location|area|trip|home|screen|above|below|please|again)\b/i.test(place)) return;
  if (/\b(?:today|tomorrow|tonight|yesterday|now|next|last|week|weekend|month|year|morning|afternoon|evening|night|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b/i.test(place)) return;
  if (/\b(?:celsius|fahrenheit|degrees|sales|stock|prices|revenue|temperature|rain|wind|weather|forecast|versus|vs)\b/i.test(place)) return;
  if (/\b(?:french|spanish|german|mandarin|chinese|arabic|italian|portuguese|japanese|russian|urdu|korean)\b/i.test(place)) return;
  return { place, period: range };
}

export function forecastSpeech(weather: Weather | undefined, period: Period, result: string): string {
  if (!weather) {
    if (result === NO_CITY) return "Which city should I check?";
    if (result === NO_MATCH) return "I couldn't find that place. Which city should I check?";
    return "I couldn't reach the weather service. Please try again in a minute.";
  }
  const city = weather.place.split(",")[0]!;
  const unit = weather.unit === "C" ? "Celsius" : "Fahrenheit";
  if (period === "tomorrow") {
    const day = weather.days[1];
    if (!day) return `I only have today's forecast for ${city}.`;
    const rain = day.rain === null ? "" : `, with a ${day.rain} percent chance of rain`;
    return `Tomorrow in ${city}, expect a low of ${day.low} and a high of ${day.high} degrees ${unit}${rain}.`;
  }
  if (period === "week" && weather.days.length > 1) {
    const highs = weather.days.map(day => day.high);
    const low = Math.min(...highs), high = Math.max(...highs);
    const range = low === high ? `stay at ${high}` : `range from ${low} to ${high}`;
    return `In ${city}, highs over the next ${highs.length} days ${range} degrees ${unit}.`;
  }
  return `${weather.words} in ${city} right now at ${weather.now} degrees ${unit}, with a high of ${weather.high} and a low of ${weather.low} today.`;
}

export function weatherAbility(deps: {
  weather(): ReturnType<typeof createOpenMeteo>;
  /** Where the user lives, if they typed it in Settings. */
  city(): string | undefined;
}): Ability<z.infer<typeof input>> {
  return {
    name: "get_weather",
    description: "Get the weather now and for the next 7 days.",
    input,
    rules: `get_weather: use it for any question about weather, also for a trip in the next 7 days. Show the result as a card. Say only the part that was asked about, such as whether to take an umbrella.`,
    async run({ place }, { signal, results }) {
      const where = place || deps.city();
      if (!where) {
        return NO_CITY;
      }
      let weather;
      try {
        weather = await deps.weather().forecast(where, signal);
      } catch (error) {
        if (!(error instanceof ServiceError) || signal.aborted) throw error;
        // A web page has no forecast to show, only a wall of text, so don't send the model there.
        return "The weather service can't be reached right now. Say so in one short sentence and suggest asking again in a minute. Don't look the weather up any other way, and show nothing.";
      }
      signal.throwIfAborted();
      if (!weather) return NO_MATCH;
      return results.forModel(
        results.add([{ kind: "weather", ...weather, url: "https://open-meteo.com/" }]),
      );
    },
  };
}
