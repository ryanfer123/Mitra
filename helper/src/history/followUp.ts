/** Link edits and answers to clarifications. A new task must never inherit a
 * pending draft just because its first word is "add" or "show". */
export function followsUp(text: string, previousReply = ""): boolean {
  const words = text.trim().toLowerCase().replace(/\s+/gu, " ")
    .replace(/^(?:(?:can|could|would|will) you |please |mitra,? |actually[, ]+|no[, ]+)+/u, "")
    .replace(/[.!?]+$/u, "");
  const task = words.replace(/^(?:(?:and|also|then|now) )+/u, "");
  if (/^(?:open|launch|start|new (?:chat|topic|session)|unrelated|another question|use my mac)\b/u.test(task)) return false;
  if (/^add (?:up |together )?(?:\d|these numbers|the numbers)|^(?:add|create|schedule) (?:a |an |another |new )*(?:meeting|event|note|appointment|call)\b|^add (?:a )?reminder to\b/u.test(task)) return false;
  if (/^(?:remind me|alert me|add (?:a |an )?(?:reminder|alert)) .*\b(?:before|earlier|prior)\b/u.test(task)) return true;
  if (/^(?:add|include|put|insert)\b/u.test(task)) {
    if (/\b(?:to|in|on|for) (?:my |the )?(?:calendar|calender|reminders|notes)\b/u.test(task)) return false;
    return words !== task || /\b(?:it|that|this|those|these|them|its|another|more|too|as well|a reminder|an alert|a location|a title|a subtitle|a stop|a paragraph|a section|a line|a row|a column|a legend|labels|details|a description|a summary)\b/u.test(task);
  }
  if (/^(?:change|edit|update|modify|switch|remove|replace|make|move|reschedule|set|rename|turn|show|explain|translate|read|repeat|summarize|shorten|expand|rotate|recolor|colour|color|extend|rewrite) (?:it|this|that|those|these|them|its)\b/u.test(task)) return true;
  if (/^(?:change|edit|update|modify|remove|replace|make|move|reschedule|rename|rotate|recolor|colour|color|extend|rewrite) the\b|^set the (?:time|date|location|title|duration|color)\b/u.test(task)) return true;
  if (/\b(?:that amount|that number|this total|that result|the previous (?:result|answer)|this calculation)\b/u.test(task)) return true;
  if (/^(?:what about|how about|instead,? |do the same|same (?:thing|for)|in (?:hindi|english|tamil|kannada|marathi|telugu)|tomorrow (?:at|instead))\b|^at \d|\b(?:the previous one|that event|this draft|the same one|the other one|to it|to that|instead)$/u.test(task)) return true;
  return /[?？]\s*$/u.test(previousReply) && task.length < 100 &&
    !/^(?:how|who|what|when|where|why|write|draw|schedule|create|plan|draft|explain|tell me|remind|show|calculate|add|make|set)\b/u.test(task);
}
