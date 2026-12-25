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
  rain: number | null;
  unit: "C" | "F";
  days: {
    day: string; icon: WeatherIcon; high: number; low: number; rain: number | null;
    hours?: { temp: HourlySeries; precip: HourlySeries; wind: HourlySeries; hour: number };
  }[];
}

export interface OpenMeteo {
  /** undefined = no such place. Throws ServiceError("Open-Meteo", …) when the service fails. */
  forecast(place: string, signal: AbortSignal): Promise<Weather | undefined>;
}

// City centres from GeoNames via https://open-meteo.com/en/docs/geocoding-api
// https://www.geonames.org/ (CC BY 4.0). Exact names only. Weather always comes from the forecast API.
const cityCentres = new Map([
  { name: "Ahmedabad", latitude: 23.02579, longitude: 72.58727 },
  { name: "Bengaluru", latitude: 12.97194, longitude: 77.59369 },
  { name: "Chennai", latitude: 13.08784, longitude: 80.27847 },
  { name: "Delhi", latitude: 28.65195, longitude: 77.23149 },
  { name: "Jaipur", latitude: 26.91962, longitude: 75.78781 },
  { name: "Kolkata", latitude: 22.56263, longitude: 88.36304 },
  { name: "Lucknow", latitude: 26.83928, longitude: 80.92313 },
  { name: "Mumbai", latitude: 19.07283, longitude: 72.88261 },
  { name: "New Delhi", latitude: 28.62137, longitude: 77.2148 },
  { name: "Pune", latitude: 18.51957, longitude: 73.85535 },
  { name: "Surat", latitude: 21.19594, longitude: 72.83023 },
].map(city => [city.name.toLowerCase(), { ...city, country: "India" }]));

const GEOCODING_URL = "https://geocoding-api.open-meteo.com/v1/search";
const FORECAST_URL = "https://api.open-meteo.com/v1/forecast";
/** Each request may take at most this long. */
// The outer ability still enforces its 12s budget across both requests.
const TIME_LIMIT_MS = 10_000;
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

type HourlySeries = (number | null)[];
const Series = z.array(z.number().nullable()).max(180).optional();
const Hourly = z.object({
  time: z.array(z.string()).max(180),
  temperature_2m: Series,
  precipitation_probability: Series,
  wind_speed_10m: Series,
});

// Index by the destination's local clock, not by UTC or an assumed day length.
// A missing sample stays a gap, even when an entire metric is unavailable.
function hourlySeries(date: string, hourly: z.infer<typeof Hourly> | undefined, clock?: string) {
  if (!hourly) return;
  const blank = (): HourlySeries => Array(24).fill(null);
  const temp = blank(), precip = blank(), wind = blank();
  for (const [i, time] of hourly.time.entries()) {
    if (!time.startsWith(date + "T")) continue;
    const h = Number(time.slice(11, 13));
    if (!Number.isInteger(h) || h < 0 || h > 23) continue;
    const t = hourly.temperature_2m?.[i];
    const p = hourly.precipitation_probability?.[i];
    const w = hourly.wind_speed_10m?.[i];
    if (t != null) temp[h] = Math.round(t);
    if (p != null && p >= 0 && p <= 100) precip[h] = Math.round(p);
    if (w != null && w >= 0) wind[h] = Math.round(w);
  }
  if (![temp, precip, wind].some(series => series.some(v => v !== null))) return;
  const hour = clock?.startsWith(date + "T") ? Number(clock.slice(11, 13)) : 12;
  return { temp, precip, wind, hour: Number.isInteger(hour) && hour >= 0 && hour < 24 ? hour : 12 };
}

const ForecastAnswer = z.object({
  hourly: Hourly.optional().catch(undefined),
  current: z.object({
    time: z.string().optional(),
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

export function createOpenMeteo(options: { region?: string; fetch?: typeof fetch; timing?: (event: string, ms: number) => void }): OpenMeteo {
  const doFetch = options.fetch ?? fetch;
  // Small, process-local cache. Never retain a failed, cancelled or empty lookup.
  const cache = new Map<string, { until: number; value: Weather }>();
  type Location = NonNullable<z.infer<typeof GeocodingAnswer>["results"]>[number];
  const locations = new Map<string, { until: number; value: Location }>();
  const fahrenheit = (options.region ?? "").trim().toUpperCase() === "US";

  /** One GET with a time limit (covering the body too), returning the checked answer. */
  async function get<T>(url: string, shape: z.ZodType<T>, signal: AbortSignal): Promise<T> {
    if (signal.aborted) throw signal.reason;
    const started = performance.now();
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
      options.timing?.(url.startsWith(GEOCODING_URL) ? "weather_geocoding" : "weather_data", performance.now() - started);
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
      signal.throwIfAborted();
      if (asked === "") return undefined;
      const key = asked.toLowerCase().replace(/\s+/g, " ");
      const timestamp = Date.now();
      for (const [place, hit] of cache) if (hit.until <= timestamp) cache.delete(place);
      const hit = cache.get(key);
      if (hit) return structuredClone(hit.value);

      // "Kyoto, Japan" sometimes finds nothing, while "Kyoto" does: try the part before the comma.
      // A forecast refresh for the same place need not repeat the coordinate lookup.
      for (const [place, item] of locations) if (item.until <= timestamp) locations.delete(place);
      const centre = cityCentres.get(key.replace(/,\s*india$/, ""));
      let found = centre ?? locations.get(key)?.value ?? await geocode(asked, signal);
      if (!found && asked.includes(",")) {
        const first = asked.split(",")[0]!.trim();
        if (first !== "") found = await geocode(first, signal);
      }
      if (!found) return undefined;
      signal.throwIfAborted();
      if (!centre && !locations.has(key)) {
        locations.set(key, { until: Date.now() + 3_600_000, value: found });
        if (locations.size > 12) locations.delete(locations.keys().next().value!);
      }

      const query = new URLSearchParams({
        latitude: String(found.latitude),
        longitude: String(found.longitude),
        current: "temperature_2m,apparent_temperature,weather_code,is_day",
        daily: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
        hourly: "temperature_2m,precipitation_probability,wind_speed_10m",
        wind_speed_unit: fahrenheit ? "mph" : "kmh",
        timezone: "auto",
        forecast_days: "7",
      });
      if (fahrenheit) query.set("temperature_unit", "fahrenheit");
      const { current, daily, hourly } = await get(`${FORECAST_URL}?${query}`, ForecastAnswer, signal);

      const count = Math.min(
        7,
        daily.time.length,
        daily.weather_code.length,
        daily.temperature_2m_max.length,
        daily.temperature_2m_min.length,
        daily.precipitation_probability_max.length,
      );
      if (count === 0) throw new ServiceError("Open-Meteo", "unavailable");
      const days = Array.from({ length: count }, (_, i) => ({
        day: i === 0 ? "Today" : weekday(daily.time[i]!),
        icon: describe(daily.weather_code[i]!, true).icon, // a day's icon is always the daytime one
        high: Math.round(daily.temperature_2m_max[i]!),
        low: Math.round(daily.temperature_2m_min[i]!),
        rain: daily.precipitation_probability_max[i] == null ? null : Math.round(daily.precipitation_probability_max[i]!),
        hours: hourlySeries(daily.time[i]!, hourly, current.time),
      }));
      const today = days[0]!;
      const now = describe(current.weather_code, current.is_day === 1);

      const value: Weather = {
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
      signal.throwIfAborted();
      cache.set(key, { until: Date.now() + 120_000, value: structuredClone(value) });
      if (cache.size > 12) cache.delete(cache.keys().next().value!);
      return value;
    },
  };
}
