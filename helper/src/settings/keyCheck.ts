/**
 * Finds out whether an API key works, for the marks beside the keys in Settings.
 *
 * Every check is free. OpenAI, Anthropic and Fish Audio have a page that only a good key can read.
 * Sarvam and Brave have none, so they get a request with its words left out: they look at the key
 * first, so a bad key is refused, and a good one only hears that the words are missing.
 *
 *   works    the service knows this key
 *   refused  the service answered, and doesn't know it
 *   unsure   no clear answer: no internet, or an answer we don't understand
 *   missing  there is no key to check
 */
import type { KeyResult, KeyService } from "../protocol.ts";

const REQUESTS: Record<KeyService, (key: string) => { url: string; init: RequestInit }> = {
  sarvam: (key) => ({
    url: "https://api.sarvam.ai/text-to-speech",
    init: { method: "POST", headers: { "api-subscription-key": key, "content-type": "application/json" }, body: "{}" },
  }),
  fish: (key) => ({ url: "https://api.fish.audio/wallet/self/api-credit", init: { headers: { authorization: `Bearer ${key}` } } }),
  openai: (key) => ({ url: "https://api.openai.com/v1/models", init: { headers: { authorization: `Bearer ${key}` } } }),
  anthropic: (key) => ({
    url: "https://api.anthropic.com/v1/models",
    init: { headers: { "x-api-key": key, "anthropic-version": "2023-06-01" } },
  }),
  brave: (key) => ({ url: "https://api.search.brave.com/res/v1/web/search", init: { headers: { "x-subscription-token": key } } }),
};

/** What Sarvam and Brave call a key they don't know. Both use a status that can mean other things too. */
const UNKNOWN_KEY = /invalid_api_key|SUBSCRIPTION_TOKEN_INVALID/;

export async function checkKey(
  service: KeyService,
  key: string | undefined,
  options: { fetch?: typeof fetch; timeoutMs?: number } = {},
): Promise<KeyResult> {
  const clean = key?.trim();
  if (!clean) return "missing";
  // A key is plain letters, digits and signs. Anything else can't even be sent.
  if (!/^[\x21-\x7e]+$/.test(clean)) return "refused";
  const { url, init } = REQUESTS[service](clean);
  try {
    const response = await (options.fetch ?? fetch)(url, { ...init, signal: AbortSignal.timeout(options.timeoutMs ?? 8000) });
    if (response.ok || response.status === 402 || response.status === 429) {
      await response.body?.cancel().catch(() => {});
      return "works"; // 402 and 429: out of credit or too busy, which only a known key hears
    }
    const words = await response.text();
    if (response.status === 401 || UNKNOWN_KEY.test(words)) return "refused";
    // "The words are missing" is the good answer from the two services that were asked without any.
    const askedForNothing = service === "sarvam" || service === "brave";
    return askedForNothing && (response.status === 400 || response.status === 422) ? "works" : "unsure";
  } catch {
    return "unsure";
  }
}
