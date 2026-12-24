/**
 * The short note about today that goes with every question, such as
 *   [Today is Saturday, 19 December 2026, 16:10. The user's region is IN. They live in New Delhi.]
 *
 * Where it fits: turn.ts puts it in front of the question. An AI doesn't know the date by itself, and
 * without it "the latest news" or "this weekend" mean nothing. It isn't part of the system prompt,
 * because that must stay the same every time to be cheap (the AI companies charge less for text they
 * have just seen).
 */
export function noteAboutNow(now: Date, region?: string, city?: string): string {
  const date = now.toLocaleDateString("en-GB", {
    weekday: "long", day: "numeric", month: "long", year: "numeric",
  });
  const time = now.toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" });
  const parts = [`Today is ${date}, ${time}.`];
  if (region) parts.push(`The user's region is ${region}.`);
  if (city?.trim()) parts.push(`They live in ${plain(city)}.`);
  return `[${parts.join(" ")}]`;
}

/**
 * Text that other people wrote, made safe to put inside one of our [notes]. Without brackets and
 * line breaks, it can't end the note early and pretend to be something the app or the user said.
 */
export function plain(text: string): string {
  return text.replace(/[[\]]/g, "").replace(/\s+/g, " ").trim();
}
