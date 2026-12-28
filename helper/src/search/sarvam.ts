import { randomUUID } from "node:crypto";
import { isIP } from "node:net";
import { problemForStatus, ServiceError } from "../errors.ts";
import type { SearchRequest, SearchResult, WebSearch } from "./brave.ts";

const base = "https://chat.sarvamclaw.sarvam.ai";
const valid = /^[A-Za-z0-9_-]{1,128}$/;
export class SearchSetupRequired extends Error {}

function link(value: unknown): URL | undefined {
  if (typeof value !== "string" || value.length > 2048 || /[\s<>]/u.test(value)) return;
  try {
    const url = new URL(value);
    const host = url.hostname;
    if (url.protocol !== "https:" || url.username || url.password || url.port ||
        isIP(host) || !host.includes(".") || /\.(?:local|internal|localhost|test|invalid)\.?$/i.test(host)) return;
    return url;
  } catch { return; }
}

// Only surface links present in the search tool's output. The assistant may
// summarize a source, but cannot supply a new destination or a photo to fetch.
async function readSearch(response: Response, request: SearchRequest): Promise<SearchResult[]> {
  if (!response.body) throw new ServiceError("Sarvam", "unavailable");
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  const calls = new Set<string>();
  const sources = new Set<string>();
  let size = 0, pending = "", answer = "", finished = false;
  function event(line: string) {
    if (!line.startsWith("data:")) return;
    const data = line.slice(5).trim();
    if (data === "[DONE]" || !data) return;
    const e = JSON.parse(data);
    switch (e.type) {
      case "tool-input-start":
      case "tool-input-available":
        if (e.toolName === "web_search" && typeof e.toolCallId === "string") calls.add(e.toolCallId);
        break;
      case "tool-output-available":
        if (!calls.has(e.toolCallId)) break;
        for (const value of JSON.stringify(e.output ?? "").match(/https:\/\/[^\s"<>\\]+/gu) ?? []) {
          const url = link(value.replace(/[),.\]]+$/u, ""));
          if (url) sources.add(url.href);
        }
        answer = "";
        break;
      case "text-delta":
        if (typeof e.delta === "string") answer += e.delta;
        break;
      case "finish": finished = e.finishReason === "stop"; break;
      case "error":
      case "data-stream-interrupted":
      case "data-function-call-request":
        throw new ServiceError("Sarvam", "unavailable");
    }
  }
  try {
    while (!finished) {
      const chunk = await reader.read();
      if (chunk.done) { event(pending + decoder.decode()); break; }
      size += chunk.value.length;
      if (size > 1_000_000) throw new ServiceError("Sarvam", "unavailable");
      const lines = (pending + decoder.decode(chunk.value, { stream: true })).split(/\r?\n/);
      pending = lines.pop()!;
      for (const line of lines) event(line);
    }
  } finally { await reader.cancel().catch(() => {}); }
  if (!finished || !calls.size) throw new ServiceError("Sarvam", "unavailable");
  const parsed = JSON.parse(answer.trim().replace(/^```(?:json)?\s*|\s*```$/gu, ""));
  if (!Array.isArray(parsed.results)) throw new ServiceError("Sarvam", "unavailable");
  const found: SearchResult[] = [];
  for (const item of parsed.results.slice(0, 10)) {
    const url = link(item?.url);
    if (!url || !sources.delete(url.href) || typeof item.title !== "string" || !item.title.trim() ||
        typeof item.text !== "string") continue;
    if (request.kind === "video" && (!/^(?:www\.)?youtube\.com$/.test(url.hostname) ||
        url.pathname !== "/watch" || !/^[\w-]{11}$/.test(url.searchParams.get("v") ?? ""))) continue;
    found.push({ title:item.title.trim().slice(0,140), source:url.hostname.replace(/^www\./, ""),
      text:item.text.slice(0,240), forAI:item.text.slice(0,1200), url:url.href });
  }
  return found;
}

export function sarvamSearch(options: {key?:string; agent?:string; fetch?:typeof fetch}): WebSearch {
  return {
    async search(request, signal) {
      const { key, agent } = options;
      if (!key) throw new ServiceError("Sarvam","missing_key");
      if (!agent || !valid.test(agent)) throw new SearchSetupRequired();
      const post = async (path:string, body:unknown) => {
        signal.throwIfAborted();
        const response = await (options.fetch ?? fetch)(base + path, {
          method:"POST", redirect:"error", signal, body:JSON.stringify(body),
          headers:{ "Content-Type":"application/json", Authorization:"Bearer " + key, "X-Panja-Origin":"managed_agents" },
        });
        if (!response.ok) throw new ServiceError("Sarvam",problemForStatus(response.status));
        return response;
      };
      try {
        const session = await (await post("/v1/conversations", {agentId:agent})).json() as {id?:string};
        if (typeof session.id !== "string" || !valid.test(session.id)) throw new ServiceError("Sarvam","unavailable");
        const reply = await post("/v1/responses", {id:session.id,agentId:agent,
          message:{id:randomUUID(),role:"user",parts:[{type:"text",text:JSON.stringify(request)}]}});
        return await readSearch(reply,request);
      } catch (error) {
        signal.throwIfAborted();
        if (error instanceof ServiceError) throw error;
        throw new ServiceError("Sarvam","unavailable");
      }
    },
  };
}
