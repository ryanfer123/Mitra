/**
 * The ability to find places: the nearest coffee shop, a good café in some area, sights for a trip.
 *
 * Where it fits: one of the abilities in index.ts. places/appPlaces.ts asks the Mac app, which uses
 * Apple's maps. This file turns the answer into numbered things the AI can show as cards, or together
 * on one map (see show.ts).
 */
import { z } from "zod";
import type { Places } from "../places/appPlaces.ts";
import type { Ability } from "./types.ts";

const input = z.object({
  queries: z.array(z.string().trim().min(1).max(100)).min(1).max(8)
    .describe('One kind of place, such as ["Starbucks"], gives up to 5 of them. Several names, such as ["Kinkaku-ji", "Nijo Castle"], give the best match of each'),
  // Required, and "me" must be written out. When it could be left out, the AI filled in the user's
  // home city for "the nearest", which is wrong as soon as they are somewhere else.
  near: z.string().trim().min(1).max(100)
    .describe('"me" for where the user is right now, or the area they named, such as "Gion, Kyoto"'),
});

/** A link that opens directions in Google Maps. With several places, it visits them in order. */
export function directionsUrl(places: { title: string; address: string }[]): string {
  const texts = places.map(({ title, address }) => [title, address].filter(Boolean).join(", ").slice(0, 200));
  const query = new URLSearchParams({ api: "1", destination: texts.at(-1) ?? "" });
  if (texts.length > 1) query.set("waypoints", texts.slice(0, -1).join("|"));
  return `https://www.google.com/maps/dir/?${query}`;
}

export function placesAbility(places: Places): Ability<z.infer<typeof input>> {
  return {
    name: "find_places",
    description: "Find shops, cafés, sights, stations and other places, with the time to get there.",
    input,
    rules: `find_places: use it for "the nearest …", "a café near …" and the stops of a trip. For "nearest", "nearby", "how far" and "around here", near is always "me", never the city they live in. For the nearest one, show Map([n]) with just that place, so the map draws the way there, and the travel times it returned beside it. For several options, one Map([numbers]) and Show(n) cards, which open Google Maps when clicked. Places found for the user to pick from or go to are always shown, never only spoken. For a trip, first choose every sight you will put in the plan, up to 8, and look them all up by name in one call: only those get a photo and a pin. Then show one Map of them and a Day card for every day (or a custom layout). It knows nothing about ratings, prices or opening hours.`,
    async run({ queries, near }, { signal, results }) {
      const found = await places.find(queries, near.toLowerCase() === "me" ? undefined : near, signal);
      switch (found.error) {
        case "asking":
          return "Not done yet: macOS is asking the user right now whether Mitra may use their location. Tell them to allow it and then ask again, or to name an area.";
        case "not_allowed":
          return "Not done: Mitra isn't allowed to use the location. Ask the user which area to search in. They can also allow it in System Settings, under Privacy & Security, Location Services.";
        case "not_found":
          return "Nothing was found.";
        case "failed":
          return "It failed: Apple's maps didn't answer. Tell the user in one short sentence.";
      }
      if (!found.places?.length) return "Nothing was found.";
      const numbers = results.add(
        found.places.map((place) => ({
          kind: "place" as const, ...place, url: directionsUrl([place]),
          // Sights asked for by name have a page in Wikipedia. The nearest café doesn't.
          ...(queries.length > 1 ? { photoOf: `${place.title} ${found.from ?? ""}`.trim() } : {}),
        })),
      );
      // Say where distances start, so the AI never says "two minutes from you" about another city.
      const from = found.places.some((p) => p.metres !== undefined)
        ? `Distances and times are from ${found.from ?? "where the user is now"}.\n\n`
        : "";
      return from + results.forModel(numbers);
    },
  };
}
