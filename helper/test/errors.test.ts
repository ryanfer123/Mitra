// The exact sentences users see when a service fails.
import { expect, test } from "vitest";
import { messageFor, problemForStatus, ServiceError } from "../src/errors.ts";

test("each problem has a clear sentence that names the service", () => {
  expect(messageFor(new ServiceError("Sarvam", "missing_key"))).toBe("Add your Sarvam key in Settings.");
  expect(messageFor(new ServiceError("Sarvam", "bad_key"))).toBe("Sarvam didn't accept your key. Check it in Settings.");
  expect(messageFor(new ServiceError("Sarvam", "limit"))).toBe("You've reached your Sarvam limit.");
  expect(messageFor(new ServiceError("Sarvam", "unavailable"))).toBe("Can't reach Sarvam. Check your internet.");
  expect(messageFor(new ServiceError("OpenAI", "refused"))).toBe("OpenAI refused the request. Try another model or voice in Settings.");
  expect(messageFor(new ServiceError("OpenAI", "flagged"))).toBe("OpenAI wouldn't answer that. Try asking in other words.");
  expect(messageFor(new TypeError("secret detail"))).toBe("Something went wrong. Try again.");
});

test("HTTP statuses become problems", () => {
  expect([401, 403, 402, 429, 400, 404, 500, 503].map(problemForStatus)).toEqual([
    "bad_key", "bad_key", "limit", "limit", "refused", "refused", "unavailable", "unavailable",
  ]);
});

test("Brave and Open-Meteo name themselves in the sentence", () => {
  expect(messageFor(new ServiceError("Brave", "missing_key"))).toBe("Add your Brave key in Settings.");
  expect(messageFor(new ServiceError("Brave", "limit"))).toBe("You've reached your Brave limit.");
  expect(messageFor(new ServiceError("Open-Meteo", "unavailable"))).toBe("Can't reach Open-Meteo. Check your internet.");
});
