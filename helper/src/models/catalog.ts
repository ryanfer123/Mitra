/**
 * The list of models the user can pick in Settings, and the factory that builds one.
 *
 * Where it fits: the turn runner calls createModel(id, keys) and gets back a ChatModel. It never
 * needs to know whether GPT or Claude is behind it; this file is the only place that decides.
 */
import { createSarvamModel } from "./sarvam.ts";
import { createAnthropicModel } from "./anthropic.ts";
import { fastFirst } from "./fast.ts";
import { createOpenAIModel } from "./openai.ts";
import type { ChatModel } from "./types.ts";

export interface ModelInfo {
  id: string;
  label: string;
  vendor: "sarvam" | "openai" | "anthropic";
  /** The company offers a fast mode for this model: the same answers sooner, at twice the price. */
  fast?: boolean;
}

/** Keep in step with ModelChoice in app/Sources/Mitra/Settings/SettingsStore.swift. */
export const MODELS: readonly ModelInfo[] = [
  { id: "sarvam-105b-conversations", label: "Sarvam 105B Conversations", vendor: "sarvam" },
  { id: "sarvam-105b", label: "Sarvam 105B", vendor: "sarvam" },
  { id: "gemma4", label: "Gemma 4 31B", vendor: "sarvam" },
  { id: "gpt-6-luna", label: "GPT-6 Luna", vendor: "openai", fast: true },
  { id: "gpt-6.2-sol", label: "GPT-6.2 Sol", vendor: "openai", fast: true },
  { id: "gpt-6.3-astra", label: "GPT-6.3 Astra", vendor: "openai", fast: true },
  { id: "claude-sonnet-5-5", label: "Claude Sonnet 5.5", vendor: "anthropic" },
  { id: "claude-opus-5-5", label: "Claude Opus 5.5", vendor: "anthropic", fast: true },
  { id: "claude-fable-5-2", label: "Claude Fable 5.2", vendor: "anthropic", fast: true },
];

export const DEFAULT_MODEL = "sarvam-105b-conversations";

/** The cheap, quick model for the work the user doesn't wait on: the learning pass and the research and
 * tidying robots. */
export const CHEAP_MODEL = DEFAULT_MODEL;

export interface ModelKeys {
  sarvam?: string | undefined;
  openai?: string | undefined;
  anthropic?: string | undefined;
}

export interface ModelOptions {
  /**
   * The user chose Fast in Settings. Does nothing for a model without a fast mode. Background work
   * leaves this out: nobody is waiting for it, and it would cost twice as much.
   */
  fast?: boolean | undefined;
  /** Called when the company refused fast mode, so the answer comes at normal speed. */
  onFastRefused?: () => void;
  /** Lets a test replace the network with a fake. */
  fetch?: typeof fetch;
}

/**
 * Build the model for `id`. An unknown id quietly becomes the default model.
 * A missing key does not throw here; the error appears when the model is used.
 */
export function createModel(id: string, keys: ModelKeys, options: ModelOptions = {}): ChatModel {
  const info = MODELS.find((m) => m.id === id) ?? MODELS.find((m) => m.id === DEFAULT_MODEL)!;
  if (info.vendor === "sarvam") return createSarvamModel(info.id, keys.sarvam, options.fetch);
  const build = (fast: boolean) =>
    info.vendor === "openai"
      ? createOpenAIModel(info.id, keys.openai, { fetch: options.fetch, fast })
      : createAnthropicModel(info.id, keys.anthropic, { fetch: options.fetch, fast });
  return options.fast && info.fast ? fastFirst(build(true), build(false), options.onFastRefused) : build(false);
}
