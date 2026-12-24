// Only change a solid's positional material. Never rewrite labels, options or actions.
const material = /^(\w+)\s*=\s*(?:Sphere|Box|Cyl|Torus|Tube|Plane|Lathe|Extrude|Gear|Helix)\([^"{}]*?,\s*"(?:paint:)?(#[a-f0-9]{6}|[a-z]+)"(?=\s*[,\)])/i;
const palette = new Map(Object.entries({
  red:"#E14242", orange:"#FF842E", yellow:"#FFCA36", green:"#30BB77", blue:"#3284FF",
  teal:"#12B6AC", pink:"#FF72AC", purple:"#9555EE", white:"#F2F6FF", black:"#202531", grey:"#8993A6", gray:"#8993A6",
}));
const key = (s: string) => s.toLowerCase().replace(/[ _-]/g,"");
const paint = (code: string, hex: string) => code.replace(material, prefix =>
  prefix.slice(0, prefix.indexOf('"')) + '"paint:' + hex + '"');

export function fixMaterial(code: string): string {
  const hex = material.exec(code)?.[2];
  return hex?.startsWith("#") ? paint(code, hex) : code;
}

export function colorEdit(request: string, drawing: string[], focus?: string): string[] | undefined {
  const command = /^(?:please )?(?:make|change|colou?r|paint|turn) (?:the )?([\w -]{1,50}?)(?: atoms?)?(?: to)? ([a-z]+)[.!?]*$/i.exec(request.trim());
  const hex = command && palette.get(command[2]!.toLowerCase());
  if (!command || !hex) return;
  const word = key(command[1]!);
  const target = focus && /^(it|this|that|thispart|thatpart|selectedpart)$/.test(word) ? key(focus) : word;
  const ids = new Set<string>();
  for (const code of drawing) {
    const label = /^\w+\s*=\s*Label\(\s*(\w+)\s*,\s*"([^"]+)"/.exec(code);
    if (!label) continue;
    const name = label[2]!.replace("ऑक्सीजन","Oxygen").replace("कार्बन","Carbon").replace("हाइड्रोजन","Hydrogen");
    if (key(name) === target) ids.add(label[1]!);
  }
  if ((ids.has("stator") || target === "stator") && drawing.some(line => line.startsWith("statorShell = Cyl("))) {
    ids.add("stator");
    ids.add("statorShell");
  }
  // The outer atoms of the local models share one label.
  const outer = ids.has("atom0") && drawing.some(code => /^root = Figure\("(H₂O|CO₂|CH₄) · /.test(code));
  const lines = drawing.flatMap(code => {
    const id = material.exec(code)?.[1];
    if (!id || !(ids.has(id) || (!ids.size && key(id) === target) || (outer && /^atom\d+$/.test(id)))) return [];
    return [paint(code, hex)];
  });
  return lines.length ? lines : undefined;
}
