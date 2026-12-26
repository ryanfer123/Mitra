// The model supplies plain cell values. It never has to build a nested table
// expression, and the voice never reads out separators or raw drawing code.
export const comparisonInstructions = [
  "Mitra will construct Table() locally. Do not write code or markdown.",
  "First line: one sentence under 20 words naming both subjects and a specific advantage or tradeoff. State which does what better.",
  "Second line: the attribute heading and the actual names of the two subjects separated by |.",
  "Next 2 to 4 lines: one attribute and two concrete values separated by |. Use everyday words, 2 to 6 per cell. Avoid jargon, unsupported lifespans, universal claims and bare ratings. Check for reversed columns.",
].join("\n");

export function comparisonCard(response: string) {
  const rows: string[][] = [];
  let speech = "";
  for (const raw of response.split(/\r?\n/)) {
    const line = raw.replace(/\*\*|__|\x60/g, "").trim();
    if (!line || /^(?:\w+\s*=\s*\w+\(|#|<)/.test(line)) continue;
    if (!line.includes("|")) {
      if (!speech && !rows.length && line.length <= 320) speech = line.replace(/^(?:takeaway|summary):\s*/i, "");
      continue;
    }
    const cells = line.replace(/^\||\|$/g, "").split("|").map(c => c.trim());
    if (cells.length !== 3 || cells.some(c => !c || c.length > 96 || /^[:\s-]+$|^(?:value|subject|option|item) [AB]$|[<>\u0000-\u001f]/i.test(c))) continue;
    rows.push(cells);
    if (rows.length === 5) break;
  }
  const [head, ...body] = rows;
  const lines: string[] = [];
  if (head && body.length && head[1] !== head[2] && !(head[1] === "A" && head[2] === "B")) {
    const columns = head.map((title, i) => "Col(" + JSON.stringify(title) + ", " + JSON.stringify(body.map(row => row[i])) + ")");
    lines.push("root = Stack([comparison])", "comparison = Table([" + columns.join(", ") + "])");
    if (!speech) speech = head[1] + ": " + body[0]![1] + ". " + head[2] + ": " + body[0]![2] + ".";
  }
  return { speech, lines };
}
