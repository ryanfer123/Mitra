import OpenAI from "openai";
import type { ChatCompletionMessageParam, ChatCompletionMessageFunctionToolCall } from "openai/resources/chat/completions";
import { ServiceError, problemForStatus } from "../errors.ts";
import type { ChatMessage, ChatModel } from "./types.ts";

type Call = ChatCompletionMessageFunctionToolCall;

function history(messages: ChatMessage[]): ChatCompletionMessageParam[] {
  return messages.flatMap((message): ChatCompletionMessageParam[] => {
    if (message.role === "tools") {
      return [
        { role: "assistant", content: null, tool_calls: message.asked.replay as Call[] },
        ...message.results.map(({ id, text }) => ({ role: "tool" as const, tool_call_id: id, content: text })),
      ];
    }
    return [{ role: message.role, content: message.content }];
  });
}

export function createSarvamModel(model: string, key?: string, transport?: typeof fetch): ChatModel {
  let client: OpenAI | undefined;
  return {
    async *stream({ system, messages, tools, toolsOff, signal, onActivity }) {
      if (signal.aborted) return;
      if (!key?.trim()) throw new ServiceError("Sarvam", "missing_key");
      client ??= new OpenAI({
        apiKey: key.trim(), baseURL: "https://api.sarvam.ai/v2", maxRetries: 0, fetch: transport,
      });
      const pending = new Map<number, Call>();
      try {
        const stream = await client.chat.completions.create({
          model, stream: true, max_tokens: 4096,
          messages: [
            { role: "system", content: system + "\nThis session is text only. You cannot see screen images. Never guess their contents." },
            ...history(messages),
          ],
          ...(tools?.length ? {
            tools: tools.map(tool => ({
              type: "function" as const,
              function: { name: tool.name, description: tool.description, parameters: tool.parameters as Record<string, unknown> },
            })),
            tool_choice: toolsOff ? "none" as const : "auto" as const,
          } : {}),
        }, { signal });
        let finished = false;
        for await (const chunk of stream) {
          if (signal.aborted) return;
          onActivity?.();
          const choice = chunk.choices[0];
          if (!choice) continue;
          if (choice.delta.content) yield choice.delta.content;
          for (const part of choice.delta.tool_calls ?? []) {
            let call = pending.get(part.index);
            if (!call) {
              call = { id: "", type: "function", function: { name: "", arguments: "" } };
              pending.set(part.index, call);
            }
            if (part.id) call.id = part.id;
            if (part.function?.name) call.function.name += part.function.name;
            if (part.function?.arguments) call.function.arguments += part.function.arguments;
          }
          if (choice.finish_reason === "stop" || choice.finish_reason === "tool_calls") finished = true;
        }
        if (signal.aborted) return;
        if (!finished) throw new ServiceError("Sarvam", "unavailable");
        if (!pending.size || toolsOff) return;
        const replay = [...pending.values()];
        const calls = replay.map(({ id, function: fn }) => {
          if (!id || !tools?.some(tool => tool.name === fn.name)) throw new ServiceError("Sarvam", "refused");
          return { id, name: fn.name, input: JSON.parse(fn.arguments) as unknown };
        });
        if (new Set(calls.map(call => call.id)).size !== calls.length) throw new ServiceError("Sarvam", "refused");
        yield { calls, replay };
      } catch (error) {
        if (signal.aborted) return;
        if (error instanceof ServiceError) throw error;
        const status = error instanceof OpenAI.APIError ? error.status : undefined;
        throw new ServiceError("Sarvam", status ? problemForStatus(status) : "unavailable");
      }
    },
  };
}
