/**
 * GPT models through OpenAI's Responses API, streamed.
 *
 * Where it fits: catalog.ts builds this for the three gpt-* models. It speaks the shared
 * ChatModel shape and turns every failure into a ServiceError("OpenAI", ...).
 *
 * Why the Responses API and not Chat Completions: the older API refused tools together with low
 * thinking. This one allows both, which keeps spoken answers fast and lets the model use tools.
 */
import { createHash } from "node:crypto";
import OpenAI from "openai";
import { ServiceError, problemForStatus } from "../errors.ts";
import type { Problem } from "../errors.ts";
import type { ChatMessage, ChatModel, ToolCalls } from "./types.ts";

/** Same error mapping for every failure; kept local so each vendor file stands alone. */
function toServiceError(error: unknown): ServiceError {
  if (error instanceof ServiceError) return error;
  const { status, code } = (error ?? {}) as { status?: unknown; code?: unknown };
  if (typeof status === "number") return new ServiceError("OpenAI", problemForStatus(status));
  // No HTTP status: either the request never got an answer (offline, DNS, timeout), or the SDK
  // turned a stream event named "error" into an exception, which carries OpenAI's error code.
  return new ServiceError("OpenAI", problemForCode(typeof code === "string" ? code : undefined));
}

/** A failure that arrives inside the stream (not as an HTTP status). Only the code is looked at. */
function problemForCode(code: string | null | undefined): Problem {
  if (code === "rate_limit_exceeded" || code === "insufficient_quota") return "limit";
  if (code === "invalid_prompt") return "flagged"; // OpenAI's safety check stopped the reply.
  return "unavailable";
}

/**
 * Our messages in the Responses API's "input" list.
 * With images, the text becomes a list of parts, read in order.
 * A "tools" message becomes the model's own earlier output (unchanged, so its hidden thinking
 * comes along) followed by one function_call_output per result.
 */
function toInput(messages: ChatMessage[]): OpenAI.Responses.ResponseInputItem[] {
  return messages.flatMap((message): OpenAI.Responses.ResponseInputItem[] => {
    if (message.role === "tools") {
      return [
        ...(message.asked.replay as OpenAI.Responses.ResponseInputItem[]),
        ...message.results.map(({ id, text }) => ({
          type: "function_call_output" as const,
          call_id: id,
          output: text,
        })),
      ];
    }
    const { role, content, images } = message;
    if (role === "assistant" || !images?.length) return [{ role, content }];
    return [
      {
        role,
        content: [
          ...images.flatMap(({ jpeg, caption }) => [
            { type: "input_text" as const, text: caption },
            {
              type: "input_image" as const,
              // A data: URL holds the picture itself. "high" keeps small text on the screen readable.
              image_url: `data:image/jpeg;base64,${jpeg}`,
              detail: "high" as const,
            },
          ]),
          { type: "input_text" as const, text: content },
        ],
      },
    ];
  });
}

/** Every function call in a finished response, plus the whole output to send back later. */
function toToolCalls(output: OpenAI.Responses.ResponseOutputItem[]): ToolCalls | undefined {
  const calls = output.flatMap((item) => {
    if (item.type !== "function_call") return [];
    let input: unknown;
    try {
      input = JSON.parse(item.arguments);
    } catch {
      input = undefined; // Not valid JSON: let the caller report it to the model, don't crash.
    }
    return [{ id: item.call_id, name: item.name, input }];
  });
  return calls.length ? { calls, replay: output } : undefined;
}

export function createOpenAIModel(
  model: string,
  key: string | undefined,
  options: {
    fetch?: typeof fetch;
    /** OpenAI's fast mode: the same model answers sooner, at twice the price. */
    fast?: boolean;
  } = {},
): ChatModel {
  return {
    async *stream({ system, messages, tools, toolsOff, effort, signal, onActivity }) {
      // An empty or whitespace-only key counts as missing. No client is built, so no request is made.
      if (!key || !key.trim()) throw new ServiceError("OpenAI", "missing_key");
      if (signal.aborted) return;

      // The key is always passed explicitly, so the SDK never reads OPENAI_API_KEY itself.
      // No automatic retries: after a rate limit, the SDK could wait silently for a minute first.
      const client = new OpenAI({
        apiKey: key.trim(),
        maxRetries: 0,
        ...(options.fetch ? { fetch: options.fetch } : {}),
      });

      try {
        const stream = await client.responses.create(
          {
            model,
            stream: true,
            // Nothing is kept on OpenAI's side; we send the whole conversation every time.
            store: false,
            // "default" is normal speed. It is always said out loud, because an OpenAI project can be
            // set to use fast mode, at twice the price, for requests that don't mention it.
            service_tier: options.fast ? "fast" : "default",
            // Hands back the hidden thinking in encrypted form, so after a tool runs the model
            // continues from its own thoughts instead of starting over.
            include: ["reasoning.encrypted_content"],
            // Medium: enough thought to plan tool calls, layouts and 3D scenes, without the long
            // silent wait of "high" before the first spoken word. Don't use "none": GPT-6 Luna then
            // drew everything after it had finished speaking.
            reasoning: { effort: effort ?? "medium" },
            // This limit also counts the model's hidden reasoning, so give plenty of room for
            // thinking plus custom widget or 3D output.
            max_output_tokens: 16000,
            instructions: system,
            // Requests with the same instructions go to the same cache, so the long system prompt is
            // read back on later turns and tool rounds instead of processed again.
            prompt_cache_key: cacheKey(system),
            ...(tools?.length
              ? {
                  tools: tools.map(({ name, description, parameters }) => ({
                    type: "function" as const,
                    name,
                    description,
                    parameters: parameters as Record<string, unknown>,
                    strict: false,
                  })),
                  ...(toolsOff ? { tool_choice: "none" as const } : {}),
                }
              : {}),
            input: toInput(messages),
          },
          { signal },
        );
        for await (const event of stream) {
          onActivity?.();
          if (event.type === "response.output_text.delta") {
            if (event.delta) yield event.delta;
          } else if (event.type === "response.completed") {
            const calls = toToolCalls(event.response.output);
            if (calls) yield calls; // Always the last thing yielded.
          } else if (event.type === "response.incomplete") {
            return; // Cut short (for example by the token limit): end normally with the text so far.
          } else if (event.type === "response.failed") {
            throw new ServiceError("OpenAI", problemForCode(event.response.error?.code));
          } else if (event.type === "error") {
            throw new ServiceError("OpenAI", problemForCode(event.code));
          }
        }
      } catch (error) {
        if (signal.aborted) return; // The user interrupted: end quietly, not as an error.
        throw toServiceError(error);
      }
    },
  };
}

/** A short name for a system prompt, the same every time the same prompt is sent. */
export function cacheKey(system: string): string {
  return `mitra-${createHash("sha256").update(system).digest("hex").slice(0, 16)}`;
}
