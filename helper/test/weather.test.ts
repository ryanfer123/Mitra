/**
 * Tests for the Open-Meteo weather service (helper/src/weather/openMeteo.ts).
 * A fake `fetch` answers with made-up replies in Open-Meteo's format; nothing real is called.
 */
import { describe, expect, it, vi } from "vitest";
import { createOpenMeteo } from "../src/weather/openMeteo.ts";
import { ServiceError } from "../src/errors.ts";

const never = () => new AbortController().signal;
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

const kyoto = {
  results: [{ name: "Kyoto", admin1: "Kyoto", country: "Japan", country_code: "JP", latitude: 35.01, longitude: 135.75 }],
};

/** A 7-day forecast starting on Saturday 2026-12-19. */
function forecastBody(over: { code?: number; isDay?: number; daily?: Record<string, unknown> } = {}) {
  return {
    current: { temperature_2m: 7.4, apparent_temperature: 5.5, weather_code: over.code ?? 2, is_day: over.isDay ?? 1 },
    daily: {
      time: ["2026-12-19", "2026-12-20", "2026-12-21", "2026-12-22", "2026-12-23", "2026-12-24", "2026-12-25"],
      weather_code: [2, 61, 71, 95, 0, 45, 3],
      temperature_2m_max: [10.4, 9.5, 3.2, 8, 11, 7, 6.6],
      temperature_2m_min: [2.2, 4.5, -1.5, 3, 1, 0, 2],
      precipitation_probability_max: [10, 80, 60, 90, 0, 5, 20],
      ...over.daily,
    },
  };
}

/** A fetch that answers the geocoder and the forecast separately, and remembers every address. */
function fakeFetch(opts: { geo?: unknown[]; forecast?: unknown } = {}) {
  const geo = [...(opts.geo ?? [kyoto])];
  const urls: string[] = [];
  const fn = vi.fn(async (url: string | URL | Request) => {
    const u = String(url);
    urls.push(u);
    if (u.startsWith("https://geocoding-api.open-meteo.com/")) return json(geo.shift() ?? {});
    return json(opts.forecast ?? forecastBody());
  });
  return { fn: fn as unknown as typeof fetch, urls };
}

describe("createOpenMeteo", () => {
  it("looks the place up, asks for the forecast and fills in the card", async () => {
    const f = fakeFetch();
    const w = await createOpenMeteo({ fetch: f.fn }).forecast("Kyoto", never());
    expect(f.urls[0]).toBe("https://geocoding-api.open-meteo.com/v1/search?name=Kyoto&count=1&language=en&format=json");
    const second = new URL(f.urls[1]!);
    expect(second.origin + second.pathname).toBe("https://api.open-meteo.com/v1/forecast");
    expect(second.searchParams.get("latitude")).toBe("35.01");
    expect(second.searchParams.get("longitude")).toBe("135.75");
    expect(second.searchParams.get("current")).toBe("temperature_2m,apparent_temperature,weather_code,is_day");
    expect(second.searchParams.get("daily")).toBe("weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max");
    expect(second.searchParams.get("timezone")).toBe("auto");
    expect(second.searchParams.get("forecast_days")).toBe("7");
    expect(second.searchParams.has("temperature_unit")).toBe(false);
    expect(w).toMatchObject({ place: "Kyoto, Japan", now: 7, feels: 6, words: "Partly cloudy", icon: "partly", high: 10, low: 2, rain: 10, unit: "C" });
    expect(w?.days).toHaveLength(7);
    expect(w?.days[0]).toEqual({ day: "Today", icon: "partly", high: 10, low: 2, rain: 10 });
    expect(w?.days[1]).toEqual({ day: "Sun", icon: "rain", high: 10, low: 5, rain: 80 });
    expect(w?.days.map((d) => d.day)).toEqual(["Today", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"]);
  });

  it("asks for Fahrenheit in the US and says F", async () => {
    const f = fakeFetch();
    const w = await createOpenMeteo({ region: "US", fetch: f.fn }).forecast("Austin", never());
    expect(new URL(f.urls[1]!).searchParams.get("temperature_unit")).toBe("fahrenheit");
    expect(w?.unit).toBe("F");
  });

  it("returns undefined when nothing matches, and retries the part before a comma", async () => {
    const f = fakeFetch({ geo: [{}, {}] });
    expect(await createOpenMeteo({ fetch: f.fn }).forecast("Nowhereville, Mars", never())).toBeUndefined();
    expect(f.urls).toHaveLength(2);
    expect(new URL(f.urls[1]!).searchParams.get("name")).toBe("Nowhereville");

    const g = fakeFetch({ geo: [{}, kyoto] });
    expect((await createOpenMeteo({ fetch: g.fn }).forecast("Kyoto, Japan", never()))?.place).toBe("Kyoto, Japan");
    expect(g.urls).toHaveLength(3);
  });

  it("does not retry when there is no comma", async () => {
    const f = fakeFetch({ geo: [{}] });
    expect(await createOpenMeteo({ fetch: f.fn }).forecast("Atlantis", never())).toBeUndefined();
    expect(f.urls).toHaveLength(1);
  });

  it("uses the night icon after dark for clear and mainly clear only", async () => {
    for (const [code, icon] of [[0, "night"], [1, "night"], [2, "partly"], [61, "rain"]] as const) {
      const f = fakeFetch({ forecast: forecastBody({ code, isDay: 0 }) });
      expect((await createOpenMeteo({ fetch: f.fn }).forecast("Kyoto", never()))?.icon).toBe(icon);
    }
  });

  it("maps weather codes to words and icons", async () => {
    const codes = [0, 1, 2, 3, 45, 48, 51, 57, 61, 67, 71, 77, 80, 82, 85, 86, 95, 99, 42];
    const seen: string[] = [];
    for (const code of codes) {
      const f = fakeFetch({ forecast: forecastBody({ code }) });
      const w = await createOpenMeteo({ fetch: f.fn }).forecast("Kyoto", never());
      seen.push(`${code}:${w?.words}:${w?.icon}`);
    }
    expect(seen).toEqual([
      "0:Clear sky:clear", "1:Mainly clear:clear", "2:Partly cloudy:partly", "3:Overcast:cloud",
      "45:Fog:fog", "48:Fog:fog", "51:Drizzle:drizzle", "57:Drizzle:drizzle",
      "61:Rain:rain", "67:Rain:rain", "71:Snow:snow", "77:Snow:snow",
      "80:Rain showers:rain", "82:Rain showers:rain", "85:Snow showers:snow", "86:Snow showers:snow",
      "95:Thunderstorm:storm", "99:Thunderstorm:storm", "42:Cloudy:cloud",
    ]);
  });

  it("works out weekdays from the date text, whatever the Mac's time zone", async () => {
    const f = fakeFetch({ forecast: forecastBody({ daily: { time: ["2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03", "2027-01-04", "2027-01-05", "2027-01-06"] } }) });
    const w = await createOpenMeteo({ fetch: f.fn }).forecast("Kyoto", never());
    expect(w?.days.map((d) => d.day)).toEqual(["Today", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed"]);
  });

  it("tries once more after a moment when the free limit is hit", async () => {
    const good = fakeFetch({ forecast: forecastBody({}) });
    let calls = 0;
    const busyOnce = vi.fn(async (url: string, init?: RequestInit) => (++calls === 1 ? json({}, 429) : good.fn(url, init))) as unknown as typeof fetch;
    const w = await createOpenMeteo({ fetch: busyOnce }).forecast("Kyoto", never());
    expect(w?.place).toBeTruthy();
    expect(calls).toBeGreaterThan(2);
    const alwaysBusy = vi.fn(async () => json({}, 429)) as unknown as typeof fetch;
    await expect(createOpenMeteo({ fetch: alwaysBusy }).forecast("Kyoto", never())).rejects.toMatchObject({ problem: "limit" });
    expect(alwaysBusy).toHaveBeenCalledTimes(2);
  });

  it("says unavailable for a wrong shape, a server error or a dead network", async () => {
    const bad = fakeFetch({ forecast: { current: {}, daily: {} } });
    await expect(createOpenMeteo({ fetch: bad.fn }).forecast("Kyoto", never())).rejects.toMatchObject({ service: "Open-Meteo", problem: "unavailable" });

    const down = vi.fn(async () => json({}, 503)) as unknown as typeof fetch;
    await expect(createOpenMeteo({ fetch: down }).forecast("Kyoto", never())).rejects.toBeInstanceOf(ServiceError);

    const offline = vi.fn(async () => { throw new TypeError("fetch failed"); }) as unknown as typeof fetch;
    await expect(createOpenMeteo({ fetch: offline }).forecast("Kyoto", never())).rejects.toMatchObject({ problem: "unavailable" });
  });

  it("throws the caller's reason when aborted", async () => {
    const ctl = new AbortController();
    const slow = vi.fn((_u: unknown, init?: RequestInit) => new Promise<Response>((_res, rej) => {
      init?.signal?.addEventListener("abort", () => rej(init.signal!.reason));
    })) as unknown as typeof fetch;
    const p = createOpenMeteo({ fetch: slow }).forecast("Kyoto", ctl.signal);
    ctl.abort(new Error("interrupted"));
    await expect(p).rejects.toThrow("interrupted");
  });

  it("gives up after 4 seconds", async () => {
    vi.useFakeTimers();
    try {
      const hang = vi.fn((_u: unknown, init?: RequestInit) => new Promise<Response>((_res, rej) => {
        init?.signal?.addEventListener("abort", () => rej(init.signal!.reason));
      })) as unknown as typeof fetch;
      const p = createOpenMeteo({ fetch: hang }).forecast("Kyoto", never());
      const check = expect(p).rejects.toMatchObject({ service: "Open-Meteo", problem: "unavailable" });
      await vi.advanceTimersByTimeAsync(4100);
      await check;
    } finally {
      vi.useRealTimers();
    }
  });
});
