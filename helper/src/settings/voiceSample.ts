/**
 * What a voice says when you press play beside it in Settings.
 *
 * It goes to the same service as a real answer and sounds the same, so the user can pick by ear. A
 * sample is one short sentence, and the app keeps the sound, so playing it again costs nothing.
 */

const ENGLISH = "Hi, I'm Mitra. Hold Control and Option, and ask me anything.";
/** For the voices that mix English and Hindi. */
const HINGLISH = "Hi, main Mitra hoon. Control aur Option dabaiye, aur kuch bhi poochhiye.";

export const sampleFor = (voiceId: string) => voiceId === "narration" ? "Look closely. The Moon turns once as it travels around Earth." : (voiceId.includes("_enhi_") ? HINGLISH : ENGLISH);
