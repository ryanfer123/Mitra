// Only identify explicit text in the current question. No clipboard, history or screen context.
const languages = new Map(Object.entries({
  "en-IN":"English", "hi-IN":"Hindi", "bn-IN":"Bengali", "gu-IN":"Gujarati", "kn-IN":"Kannada",
  "ml-IN":"Malayalam", "mr-IN":"Marathi", "od-IN":"Odia", "pa-IN":"Punjabi", "ta-IN":"Tamil", "te-IN":"Telugu",
}));
const scripts = new Map(Object.entries({
  Latn:"Latin", Deva:"Devanagari", Beng:"Bengali", Gujr:"Gujarati", Knda:"Kannada", Mlym:"Malayalam",
  Orya:"Odia", Guru:"Gurmukhi", Taml:"Tamil", Telu:"Telugu",
}));

export function languageSample(question:string) {
  const sample=/^(?:please\s+)?(?:(?:identify|detect) (?:the )?language(?: of)?|(?:what|which) language is (?:this|that)|यह कौन सी भाषा है)\s*[:?।—-]?\s+(.{1,450})$/iu
    .exec(question.trim())?.[1]?.trim().replace(/^[“"'](.+)[”"'][?.!]?$/u,"$1");
  if (!sample || !/\p{L}/u.test(sample) || /^(?:this|that|it|in|from|the above|on\b.*|my\b.*|the (?:file|screen|clipboard|selection|image)\b.*)[?.!]*$/i.test(sample)
      || /https?:\/\//i.test(sample)) return;
  return sample;
}

export function languageCard(sample:string, data:unknown) {
  if (!data || typeof data!=="object") return;
  const {language_code:locale,script_code:script} = data as Record<string,unknown>;
  if (typeof locale!=="string" || typeof script!=="string") return;
  const name=languages.get(locale), writing=scripts.get(script);
  if (!name || !writing) return;
  const args=[sample,name,writing,locale].map(value=>JSON.stringify(value)).join(", ");
  return {kind:"language" as const,lines:["root = Stack([sample])","sample = LanguageSample("+args+")"],
    speech:["This looks like "+name+" written in the "+writing+" script."]};
}
