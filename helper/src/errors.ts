/**
 * What can go wrong with an online service, and the sentence the user sees when it does.
 *
 * Every service file turns its own odd errors (HTTP 401, a closed socket…) into one ServiceError.
 * The rest of the helper then only has to know six problems, and the wording lives in one place.
 */
export type Service = "Sarvam" | "Fish Audio" | "OpenAI" | "Anthropic" | "Brave" | "Open-Meteo";
export type Problem = "missing_key" | "bad_key" | "limit" | "refused" | "flagged" | "unavailable";

export class ServiceError extends Error {
  readonly service: Service;
  readonly problem: Problem;

  constructor(service: Service, problem: Problem) {
    // Kept free of details on purpose: this text may be logged, and details could hold user data.
    super(`${service}: ${problem}`);
    this.name = "ServiceError";
    this.service = service;
    this.problem = problem;
  }
}

/** Turn an HTTP status from a service into one of our problems. */
export function problemForStatus(status: number): Problem {
  if (status === 401 || status === 403) return "bad_key";
  if (status === 402 || status === 429) return "limit";
  // The service is there, but doesn't like what we asked for: usually an unknown model or voice.
  if (status >= 400 && status < 500) return "refused";
  return "unavailable";
}

/** The sentence to show under the notch. */
export function messageFor(error: unknown): string {
  if (!(error instanceof ServiceError)) return "Something went wrong. Try again.";
  const name = error.service;
  switch (error.problem) {
    case "missing_key":
      return `Add your ${name} key in Settings.`;
    case "bad_key":
      return `${name} didn't accept your key. Check it in Settings.`;
    case "limit":
      return `You've reached your ${name} limit.`;
    case "refused":
      return `${name} refused the request. Try another model or voice in Settings.`;
    case "flagged": // Its safety check said no, often by mistake, so other words may well work.
      return `${name} wouldn't answer that. Try asking in other words.`;
    case "unavailable":
      return `Can't reach ${name}. Check your internet.`;
  }
}
