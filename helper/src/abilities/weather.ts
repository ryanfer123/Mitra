/**
 * The ability to get the weather now and for the next week.
 *
 * Where it fits: one of the abilities in index.ts. weather/openMeteo.ts gets the numbers from
 * Open-Meteo, which is free for personal use and needs no key.
 */
import { z } from "zod";
import { ServiceError } from "../errors.ts";
import type { createOpenMeteo } from "../weather/openMeteo.ts";
import type { Ability } from "./types.ts";

const input = z.object({
  place: z
    .string()
    .trim()
    .max(100)
    .optional()
    .describe("City name in English, such as Kyoto. Leave it out for where the user lives"),
});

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
        return "You don't know where the user lives. Ask which city they mean. They can also save their city in Mitra's Settings.";
      }
      let weather;
      try {
        weather = await deps.weather().forecast(where, signal);
      } catch (error) {
        if (!(error instanceof ServiceError) || signal.aborted) throw error;
        // A web page has no forecast to show, only a wall of text, so don't send the model there.
        return "The weather service can't be reached right now. Say so in one short sentence and suggest asking again in a minute. Don't look the weather up any other way, and show nothing.";
      }
      if (!weather) return "There is no place with that name. Ask the user which city they mean.";
      return results.forModel(
        results.add([{ kind: "weather", ...weather, url: "https://open-meteo.com/" }]),
      );
    },
  };
}
