import { convert, unitList, unitName, units, type Unit } from "../measurements.ts";

const names = new Map<string, Unit>();
for (const unit of unitList) {
  for (const word of [unit, unitName(unit), unitName(unit, 1), unitName(unit, 2)]) names.set(word.toLowerCase(), unit);
}
const synonyms: Partial<Record<Unit, string[]>> = {
  c: ["°c", "° c", "degree c", "degrees c", "centigrade", "degrees centigrade"],
  f: ["°f", "° f", "degree f", "degrees f"],
  k: ["kelvin"],
  kg: ["kilo", "kilos", "kgs"], lb: ["lbs"], t: ["metric ton", "metric tons"],
  usgal: ["us gal"], impgal: ["uk gallon", "uk gallons", "imp gal"],
  usfloz: ["us fl oz"], impfloz: ["uk fluid ounce", "uk fluid ounces", "uk fl oz"],
};
for (const unit of unitList) for (const name of synonyms[unit] ?? []) names.set(name, unit);
function lookup(word: string) {
  return names.get(word.trim().replace(/(met|lit)er(s?)$/, "$1re$2").replace(/^u\.([sk])\. /, "u$1 "));
}

const small = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(" ");
const tens = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split(" ");
function belowHundred(word: string) {
  const exact = small.indexOf(word);
  if (exact >= 0) return exact;
  const parts = word.split(/[ -]/);
  const multiple = tens.indexOf(parts[0]!);
  const digit = parts[1] ? small.indexOf(parts[1]) : 0;
  if (multiple >= 2 && parts.length <= 2 && digit >= 0 && digit < 10 && (!parts[1] || digit)) return multiple * 10 + digit;
}

// Speech recognizers may return “minus forty” or “two point five” instead of numerals.
function quantity(source: string): number | undefined {
  if (source === "a" || source === "an") return 1;
  const sign = /^(?:minus |negative |[-−])/.test(source) ? -1 : 1;
  const raw = source.replace(/^(?:minus |negative |[+−-])/, "");
  if (/^(?:(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d+)?|\.\d+)$/.test(raw)) {
    return sign * Number(raw.replaceAll(",", ""));
  }
  const [whole, fractional, extra] = raw.split(" point ");
  if (extra !== undefined) return;
  const hundreds = /^([a-z]+) hundred(?: (?:and )?(.+))?$/.exec(whole!);
  let value = belowHundred(whole!);
  if (hundreds) {
    const digit = small.indexOf(hundreds[1]!);
    const rest = hundreds[2] ? belowHundred(hundreds[2]) : 0;
    if (digit < 1 || digit > 9 || rest === undefined) return;
    value = digit * 100 + rest;
  }
  if (value === undefined) return;
  if (!fractional) return sign * value;
  const digits = fractional.split(" ").map(word => small.indexOf(word));
  if (digits.some(d => d < 0 || d > 9)) return;
  return sign * Number(value + "." + digits.join(""));
}

export function conversionCard(question: string) {
  if (question.length > 160) return;
  const text = question.trim().toLowerCase().replace(/\s+/g, " ")
    .replace(/^(?:mitra,? )?(?:please )?(?:(?:can|could|would) you )?(?:please )?/, "")
    .replace(/[?!.]+$/, "").replace(/,? please$/, "")
    .replace(/^(?:convert |what(?:['’]s| is) |how much is |change |tell me )/, "")
    .replace(/(\d)(?=[a-z°])/, "$1 ");
  // Parse only a complete request. “oz to cups”, “ton”, “gallon” or a currency lack a safe standard.
  const reversed = /^how many (.+?) (?:are (?:there )?)?in (.+)$/.exec(text);
  const direct = /^(.+) (?:to|into|in|as) (.+)$/.exec(text);
  const source = reversed?.[2] ?? direct?.[1];
  const target = reversed?.[1] ?? direct?.[2];
  if (!source || !target) return;
  const to = lookup(target);
  if (!to) return;
  for (let index = source.indexOf(" "); index !== -1; index = source.indexOf(" ", index + 1)) {
    const from = lookup(source.slice(index + 1));
    if (!from || from === to) continue;
    const amount = quantity(source.slice(0, index));
    if (amount === undefined || Math.abs(amount) > 1e12 || (amount !== 0 && Math.abs(amount) < 1e-9)) continue;
    const value = convert(amount, from, to);
    if (value === undefined) continue;
    const answer = value.toPrecision(10);
    const spoken = Number(value.toPrecision(5));
    const approximation = spoken === Number(answer) ? "" : "about ";
    const verb = Math.abs(amount) === 1 || units[from][0] === "temperature" ? " is " : " are ";
    const speech = amount + " " + unitName(from, amount) + verb + approximation + spoken + " " + unitName(to, spoken) + ".";
    // Quote the amount to keep negative numbers and tiny values intact in the drawing grammar.
    return { speech, lines: ["root = Stack([converter])", `converter = Conversion("${amount}", "${from}", "${to}")`] };
  }
}
