/**
 * Picks the speaking service that owns the voice chosen in Settings.
 *
 *   "ishita", "amelia_en_conversational" ──▶ Sarvam (the default, starts sooner)
 *   "536d3a5e000945adb7038665781a4aca"   ──▶ Fish Audio (its ids are 32 hex digits)
 *
 * The choices shown to the user are in app/Sources/Mitra/Settings/SettingsStore.swift (VoiceChoice).
 */
import type { ApiKeys } from "../protocol.ts";
import { createFish } from "./fish.ts";
import { createSarvamVoice } from "./sarvamVoice.ts";
import type { TextToSpeech } from "./types.ts";

/** Used until the app has sent its settings. */
export const DEFAULT_VOICE = "ishita";

const FISH_ID = /^[0-9a-f]{32}$/;

export function createVoice(voiceId: string, keys: ApiKeys, sample = false): TextToSpeech {
  return FISH_ID.test(voiceId)
    ? createFish({ key: keys.fish, voiceId })
    : createSarvamVoice({ key: keys.sarvam, voiceId: voiceId || DEFAULT_VOICE, sample, narrationModel: process.env.MITRA_NARRATION_MODEL });
}
