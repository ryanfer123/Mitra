// Checks the two things Settings asks the helper for: whether a key works, and a voice's sample.
import { describe, expect, test } from "vitest";
import { checkKey } from "../src/settings/keyCheck.ts";
import { sampleFor } from "../src/settings/voiceSample.ts";
import type { KeyService } from "../src/protocol.ts";

/** A pretend service that always gives the same answer, and remembers what it was asked. */
function service(status: number, body: object | string = {}) {
  const asked: { url: string; init: RequestInit }[] = [];
  const fake = (async (url: string, init: RequestInit) => {
    asked.push({ url, init });
    return new Response(typeof body === "string" ? body : JSON.stringify(body), { status });
  }) as unknown as typeof fetch;
  return { fake, asked };
}

describe("checkKey", () => {
  // The refusals are what each service really answered to a made-up key on 23 December 2026.
  test.each<[KeyService, number, object]>([
    ["sarvam", 403, { error: { code: "invalid_api_key_error" } }],
    ["brave", 422, { error: { code: "SUBSCRIPTION_TOKEN_INVALID" } }],
    ["openai", 401, { error: { code: "invalid_api_key" } }],
    ["anthropic", 401, { error: { type: "authentication_error" } }],
    ["fish", 401, { status: 401, message: "Invalid token" }],
  ])("%s: a key it doesn't know is refused", async (name, status, body) => {
    expect(await checkKey(name, "made-up", { fetch: service(status, body).fake })).toBe("refused");
  });

  test.each<[KeyService, number, object]>([
    ["sarvam", 400, { error: { code: "invalid_request_error" } }],
    ["sarvam", 422, { error: { code: "unprocessable_entity_error" } }],
    ["brave", 422, { error: { code: "VALIDATION" } }],
    ["openai", 200, { data: [] }],
    ["anthropic", 200, { data: [] }],
    ["fish", 200, { credit: "0" }],
    ["openai", 429, {}],
  ])("%s: status %i means the key works", async (name, status, body) => {
    expect(await checkKey(name, "made-up", { fetch: service(status, body).fake })).toBe("works");
  });

  test.each<[KeyService, number]>([
    ["sarvam", 403], // a wall in between, not Sarvam's own "invalid key"
    ["openai", 403], // a key that may not list the models, but may still answer questions
    ["anthropic", 500],
    ["brave", 503],
  ])("%s: status %i proves nothing", async (name, status) => {
    expect(await checkKey(name, "made-up", { fetch: service(status, "<html>").fake })).toBe("unsure");
  });

  test("no internet is not the key's fault", async () => {
    const offline = (async () => Promise.reject(new TypeError("fetch failed"))) as unknown as typeof fetch;
    expect(await checkKey("sarvam", "made-up", { fetch: offline })).toBe("unsure");
  });

  test("nothing is sent for an empty key, or for one that can't be a key", async () => {
    const { fake, asked } = service(200);
    expect(await checkKey("openai", undefined, { fetch: fake })).toBe("missing");
    expect(await checkKey("openai", "  ", { fetch: fake })).toBe("missing");
    expect(await checkKey("openai", "two words", { fetch: fake })).toBe("refused");
    expect(await checkKey("openai", "ключ", { fetch: fake })).toBe("refused");
    expect(asked).toHaveLength(0);
  });

  test("Sarvam and Brave are asked without words, so the check is free", async () => {
    const sarvam = service(400);
    await checkKey("sarvam", " made-up ", { fetch: sarvam.fake });
    expect(sarvam.asked[0]!.init.body).toBe("{}");
    expect(sarvam.asked[0]!.init.headers).toMatchObject({ "api-subscription-key": "made-up" });
    const brave = service(422, { error: { code: "VALIDATION" } });
    await checkKey("brave", "made-up", { fetch: brave.fake });
    expect(brave.asked[0]!.url).not.toContain("?");
  });
});

test("the English and Hindi voices say a mixed sentence, the others English", () => {
  expect(sampleFor("ishita_enhi_companion")).toMatch(/hoon/);
  for (const id of ["ishita", "ishita_en_social", "536d3a5e000945adb7038665781a4aca"]) expect(sampleFor(id)).toMatch(/^Hi, I'm Mitra/);
});
