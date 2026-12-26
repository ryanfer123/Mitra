import { expect, it } from "vitest";
import { conversionCard } from "../src/drawing/conversion.ts";
import { convert, formatMeasurement, unitList, units, type Unit } from "../src/measurements.ts";

const examples: [string, number, Unit, Unit, number][] = [
  ["Convert minus forty degrees Celsius to Fahrenheit.", -40, "c", "f", -40],
  ["How much is 212°F in °C?", 212, "f", "c", 100],
  ["Please convert 32 F to Celsius", 32, "f", "c", 0],
  ["273.15 kelvin in °C", 273.15, "k", "c", 0],
  ["0 K to Fahrenheit", 0, "k", "f", -459.67],
  ["What’s 100 degrees Celsius in Kelvin?", 100, "c", "k", 373.15],
  ["-459.67 F to K", -459.67, "f", "k", 0],
  ["-273.15 Celsius to Kelvin", -273.15, "c", "k", 0],
  ["Thirty two degrees F in degrees C", 32, "f", "c", 0],
  ["98.6 °F in Celsius", 98.6, "f", "c", 37],
  ["5 km in m", 5, "km", "m", 5000],
  ["How many feet are in one mile?", 1, "mi", "ft", 5280],
  ["convert 3 inches to centimeters", 3, "in", "cm", 7.62],
  ["Mitra, how many metres are there in ten yards?", 10, "yd", "m", 9.144],
  ["Two point five kilometres in meters", 2.5, "km", "m", 2500],
  ["Convert twenty-three meters into millimeters", 23, "m", "mm", 23000],
  ["Convert 1,500mm to m", 1500, "mm", "m", 1.5],
  ["How many centimetres in one foot?", 1, "ft", "cm", 30.48],
  ["3 in in cm", 3, "in", "cm", 7.62],
  ["What is 1.5 miles in kilometers?", 1.5, "mi", "km", 2.414016],
  ["1 kg to g", 1, "kg", "g", 1000],
  ["Convert one hundred and ten pounds to kilograms", 110, "lb", "kg", 49.8951607],
  ["16 ounces into pounds", 16, "oz", "lb", 1],
  ["1 pound in grams", 1, "lb", "g", 453.59237],
  ["1000 milligrams to grams", 1000, "mg", "g", 1],
  ["Can you convert five kilos into milligrams?", 5, "kg", "mg", 5000000],
  ["How many kilograms are in one tonne?", 1, "t", "kg", 1000],
  ["What is .5 kilogram in grams", .5, "kg", "g", 500],
  ["Change 5 metric tons to kilograms", 5, "t", "kg", 5000],
  ["How many ounces are there in 4 lbs?", 4, "lb", "oz", 64],
  ["Convert 2 litres into millilitres", 2, "l", "ml", 2000],
  ["One US gallon to litres", 1, "usgal", "l", 3.785411784],
  ["One UK gallon to liters", 1, "impgal", "l", 4.54609],
  ["One imperial gallon to UK fluid ounces", 1, "impgal", "impfloz", 160],
  ["1 US gallon to US fl oz", 1, "usgal", "usfloz", 128],
  ["1 US fl oz to ml", 1, "usfloz", "ml", 29.5735295625],
  ["100 ml in L", 100, "ml", "l", .1],
  ["Two liters in milliliters", 2, "l", "ml", 2000],
  ["2 U.S. gallons in millilitres", 2, "usgal", "ml", 7570.823568],
  ["Please convert 1 UK fluid ounce to ml", 1, "impfloz", "ml", 28.4130625],
];
it.each(examples)("handles %s", (prompt, amount, from, to, expected) => {
  const card = conversionCard(prompt);
  expect(card?.lines[1]).toBe(`converter = Conversion("${amount}", "${from}", "${to}")`);
  expect(convert(amount, from, to)).toBeCloseTo(expected, 7);
  expect(card?.speech).toContain(String(Number(expected.toPrecision(5))));
});

it.each([
  "Convert 1 gallon into litres", "How many grams in 4 cups?", "5oz in ml", "one ton in grams",
  "Convert 15 pounds to rupees", "21 degrees into Fahrenheit", "Give me two alternatives to Celsius",
  "Convert 4m to 5 cm", "6’3 in cm", "Convert 1 kg to kg", "1e309 m to km", "-273.16 C to F",
  "-1 Kelvin to Fahrenheit", "4 km to m then erase this", "4 km to meters in Spanish", "4 m in 5 seconds",
  "Convert 8,2 km to miles", "2 mi to km; 7 miles to yards", "x".repeat(500),
])("does not guess for %s", prompt => expect(conversionCard(prompt)).toBeUndefined());

it("round-trips through all compatible pairs and refuses cross-dimension conversions", () => {
  for (const from of unitList) for (const to of unitList) {
    const result = convert(42.5, from, to);
    if (units[from][0] !== units[to][0]) expect(result).toBeUndefined();
    else expect(convert(result!, to, from)).toBeCloseTo(42.5, 10);
  }
  expect(formatMeasurement(1e-12)).not.toBe("0");
  expect(convert(Infinity, "km", "m")).toBeUndefined();
  expect(convert(Number.MAX_VALUE, "km", "m")).toBeUndefined();
});
