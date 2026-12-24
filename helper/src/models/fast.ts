/**
 * Fast mode that never costs the user an answer.
 *
 * Where it fits: when the user picked Fast in Settings, catalog.ts builds the model twice, once fast
 * and once normal, and joins them here. The fast one is asked first. A company can refuse it while
 * normal speed still works: Anthropic gives fast mode a limit of its own, and an account may not have
 * it at all. Then the normal one answers instead.
 */
import { ServiceError } from "../errors.ts";
import type { ChatModel } from "./types.ts";

/** onRefused: called once, when the fast model was refused and the normal one takes over. */
export function fastFirst(fast: ChatModel, normal: ChatModel, onRefused?: () => void): ChatModel {
  // Remembered for the rest of the turn, so its next tool rounds don't ask in vain again.
  let refused = false;
  return {
    async *stream(request) {
      if (!refused) {
        let started = false;
        try {
          for await (const piece of fast.stream(request)) {
            started = true;
            yield piece;
          }
          return;
        } catch (error) {
          // Once words are out, a second try would say them again.
          if (started || !worthRetrying(error)) throw error;
          refused = true;
          onRefused?.();
        }
      }
      yield* normal.stream(request);
    },
  };
}

/** Without a key, or after the safety check said no, normal speed would only fail the same way. */
function worthRetrying(error: unknown): boolean {
  return error instanceof ServiceError && error.problem !== "missing_key" && error.problem !== "flagged";
}
