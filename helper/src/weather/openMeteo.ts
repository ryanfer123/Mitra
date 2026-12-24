/**
 * Open-Meteo "weather": finds a place by name and returns today's weather and a 7-day forecast.
 *
 * Where it fits: the get_weather ability (abilities/weather.ts) calls forecast() and puts the
 * result in the ResultMemory, where it is shown as a Weather card. Open-Meteo is free and needs
 * no key. Only the place's name is sent to it, never coordinates from the Mac.
 *
 *   "Kyoto" ──▶ geocoding API ──▶ latitude/longitude ──▶ forecast API ──▶ Weather
 */
import { z } from "zod";
import { ServiceError, problemForStatus } from "../errors.ts";

export type WeatherIcon = "clear" | "night" | "partly" | "cloud" | "fog" | "drizzle" | "rain" | "snow" | "storm";

export interface Weather {
  place: string;
  now: number;
  feels: number;
  words: string;
  icon: WeatherIcon;
  high: number;
  low: number;
  rain: number;
  unit: "C" | "F";
  days: { day: string; icon: WeatherIcon; high: number; low: number; rain: number }[];
}

export interface OpenMeteo {
  /** undefined = no such place. Throws ServiceError("Open-Meteo", …) when the service fails. */
  forecast(place: string, signal: AbortSignal): Promise<Weather | undefined>;
}

const GEOCODING_URL = "https://geocoding-api.open-meteo.com/v1/search";
const FORECAST_URL = "https://api.open-meteo.com/v1/forecast";
/** Each request may take at most this long. */
const TIME_LIMIT_MS = 4000;
/** How long to wait before the one second try after "too many requests". */
const RETRY_MS = 700;

// The shapes we expect back. A wrong shape means "unavailable", never a crash further on.
const GeocodingAnswer = z.object({
  results: z
    .array(
      z.object({
        name: z.string(),
        country: z.string().optional(),
        latitude: z.number(),
        longitude: z.number(),
      }),
    )
    .optional(), // missing when nothing matches
});

const ForecastAnswer = z.object({
  current: z.object({
    temperature_2m: z.number(),
    apparent_temperature: z.number(),
    weather_code: z.number(),
    is_day: z.number(),
  }),
  daily: z.object({
    time: z.array(z.string().regex(/^\d{4}-\d{2}-\d{2}/)).min(1),
    weather_code: z.array(z.number()),
    temperature_2m_max: z.array(z.number()),
    temperature_2m_min: z.array(z.number()),
    // Can be null for days too far ahead for a rain chance.
    precipitation_probability_max: z.array(z.number().nullable()),
  }),
});

/** WMO weather code → plain words and the icon the card draws. */
function describe(code: number, isDay: boolean): { words: string; icon: WeatherIcon } {
  if (code === 0) return { words: "Clear sky", icon: isDay ? "clear" : "night" };
  if (code === 1) return { words: "Mainly clear", icon: isDay ? "clear" : "night" };
  if (code === 2) return { words: "Partly cloudy", icon: "partly" };
  if (code === 3) return { words: "Overcast", icon: "cloud" };
  if (code === 45 || code === 48) return { words: "Fog", icon: "fog" };
  if (code >= 51 && code <= 57) return { words: "Drizzle", icon: "drizzle" };
  if (code >= 61 && code <= 67) return { words: "Rain", icon: "rain" };
  if (code >= 71 && code <= 77) return { words: "Snow", icon: "snow" };
  if (code >= 80 && code <= 82) return { words: "Rain showers", icon: "rain" };
  if (code === 85 || code === 86) return { words: "Snow showers", icon: "snow" };
  if (code >= 95 && code <= 99) return { words: "Thunderstorm", icon: "storm" };
  return { words: "Cloudy", icon: "cloud" };
}

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

/** "2026-12-20" → "Sun". Reads the date as UTC so the Mac's time zone can't shift it by a day. */
function weekday(date: string): string {
  const [y, m, d] = date.slice(0, 10).split("-").map(Number);
  return WEEKDAYS[new Date(Date.UTC(y!, m! - 1, d!)).getUTCDay()]!;
}

export function createOpenMeteo(options: { region?: string; fetch?: typeof fetch }): OpenMeteo {
  const doFetch = options.fetch ?? fetch;
  const fahrenheit = (options.region ?? "").trim().toUpperCase() === "US";

  /** One GET with a time limit (covering the body too), returning the checked answer. */
  async function get<T>(url: string, shape: z.ZodType<T>, signal: AbortSignal): Promise<T> {
    if (signal.aborted) throw signal.reason;
    const timeout = new AbortController();
    const timer = setTimeout(() => timeout.abort(), TIME_LIMIT_MS);
    try {
      let raw: unknown;
      try {
        let response = await doFetch(url, { signal: AbortSignal.any([signal, timeout.signal]) });
        // Open-Meteo's free limit is counted per address, so a busy shared network can hit it
        // for a moment: one short wait and a second try usually gets through.
        if (response.status === 429) {
          await response.body?.cancel().catch(() => {});
          await new Promise((resolve) => setTimeout(resolve, RETRY_MS));
          response = await doFetch(url, { signal: AbortSignal.any([signal, timeout.signal]) });
        }
        if (!response.ok) {
          await response.body?.cancel().catch(() => {});
          throw new ServiceError("Open-Meteo", problemForStatus(response.status));
        }
        raw = await response.json();
      } catch (error) {
        if (signal.aborted) throw signal.reason; // the user interrupted: not a service problem
        if (error instanceof ServiceError) throw error;
        throw new ServiceError("Open-Meteo", "unavailable"); // offline, too slow, or not JSON
      }
      const parsed = shape.safeParse(raw);
      if (!parsed.success) throw new ServiceError("Open-Meteo", "unavailable");
      return parsed.data;
    } finally {
      clearTimeout(timer);
    }
  }

  async function geocode(name: string, signal: AbortSignal) {
    const query = new URLSearchParams({ name, count: "1", language: "en", format: "json" });
    const answer = await get(`${GEOCODING_URL}?${query}`, GeocodingAnswer, signal);
    return answer.results?.[0];
  }

  return {
    async forecast(place, signal) {
      const asked = place.trim();
      if (asked === "") return undefined;

      // "Kyoto, Japan" sometimes finds nothing, while "Kyoto" does: try the part before the comma.
      let found = await geocode(asked, signal);
      if (!found && asked.includes(",")) {
        const first = asked.split(",")[0]!.trim();
        if (first !== "") found = await geocode(first, signal);
      }
      if (!found) return undefined;

      const query = new URLSearchParams({
        latitude: String(found.latitude),
        longitude: String(found.longitude),
        current: "temperature_2m,apparent_temperature,weather_code,is_day",
        daily: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
        timezone: "auto",
        forecast_days: "7",
      });
      if (fahrenheit) query.set("temperature_unit", "fahrenheit");
      const { current, daily } = await get(`${FORECAST_URL}?${query}`, ForecastAnswer, signal);

      const count = Math.min(
        7,
        daily.time.length,
        daily.weather_code.length,
        daily.temperature_2m_max.length,
        daily.temperature_2m_min.length,
        daily.precipitation_probability_max.length,
      );
      const days = Array.from({ length: count }, (_, i) => ({
        day: i === 0 ? "Today" : weekday(daily.time[i]!),
        icon: describe(daily.weather_code[i]!, true).icon, // a day's icon is always the daytime one
        high: Math.round(daily.temperature_2m_max[i]!),
        low: Math.round(daily.temperature_2m_min[i]!),
        rain: Math.round(daily.precipitation_probability_max[i] ?? 0),
      }));
      const today = days[0]!;
      const now = describe(current.weather_code, current.is_day === 1);

      return {
        place: found.country ? `${found.name}, ${found.country}` : found.name,
        now: Math.round(current.temperature_2m),
        feels: Math.round(current.apparent_temperature),
        words: now.words,
        icon: now.icon,
        high: today.high,
        low: today.low,
        rain: today.rain,
        unit: fahrenheit ? "F" : "C",
        days,
      };
    },
  };
}
