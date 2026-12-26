// Pure shared calculations. The spoken answer and editable panel use the same factors.
// International lengths, avoirdupois mass and SI temperatures. Volumes name the gallon standard.
export const units = {
  mm: ["length", "millimetre", 0.001],
  cm: ["length", "centimetre", 0.01],
  m: ["length", "metre", 1],
  km: ["length", "kilometre", 1000],
  in: ["length", "inch", 0.0254],
  ft: ["length", "foot", 0.3048],
  yd: ["length", "yard", 0.9144],
  mi: ["length", "mile", 1609.344],
  mg: ["mass", "milligram", 0.000001],
  g: ["mass", "gram", 0.001],
  kg: ["mass", "kilogram", 1],
  lb: ["mass", "pound", 0.45359237],
  oz: ["mass", "ounce", 0.45359237 / 16],
  t: ["mass", "tonne", 1000],
  ml: ["volume", "millilitre", 0.001],
  l: ["volume", "litre", 1],
  usgal: ["volume", "US gallon", 3.785411784],
  impgal: ["volume", "imperial gallon", 4.54609],
  usfloz: ["volume", "US fluid ounce", 3.785411784 / 128],
  impfloz: ["volume", "imperial fluid ounce", 4.54609 / 160],
  c: ["temperature", "Celsius", 1],
  f: ["temperature", "Fahrenheit", 5 / 9],
  k: ["temperature", "kelvin", 1],
} as const;

export type Unit = keyof typeof units;
export const unitList = Object.keys(units) as Unit[];
export function isUnit(id: string): id is Unit {
  return Object.hasOwn(units, id);
}

export function unitName(unit: Unit, amount?: number): string {
  const name = units[unit][1];
  if (unit === "c" || unit === "f") {
    return amount === undefined ? name : (Math.abs(amount) === 1 ? "degree " : "degrees ") + name;
  }
  if (amount !== undefined && Math.abs(amount) === 1) return name;
  return unit === "ft" ? "feet" : unit === "in" ? "inches" : name + "s";
}

export function convert(amount: number, from: Unit, to: Unit): number | undefined {
  if (!Number.isFinite(amount) || units[from][0] !== units[to][0]) return;
  let value: number;
  if (units[from][0] === "temperature") {
    const min = from === "c" ? -273.15 : from === "f" ? -459.67 : 0;
    if (amount < min) return;
    const celsius = from === "k" ? amount - 273.15 : from === "f" ? (amount - 32) * 5 / 9 : amount;
    value = to === "k" ? celsius + 273.15 : to === "f" ? celsius * 9 / 5 + 32 : celsius;
    if (to === "k" && amount === min) return 0;
  } else {
    value = amount * (units[from][2] / units[to][2]);
  }
  if (from === to) return amount;
  return Number.isFinite(value) ? value : undefined;
}

// Strip binary rounding noise without turning tiny conversions into zero.
export function formatMeasurement(value: number): string {
  const rounded = Number(value.toPrecision(7));
  const plain = rounded.toString();
  return plain.length <= 11 ? plain : rounded.toExponential(4).replace("e+", "e");
}
