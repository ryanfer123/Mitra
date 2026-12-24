// sanitize.ts: stops the AI from choosing the panel's background or height, by any spelling.
// Fits in: src/main.ts runs every statement through cleanStatement() before it reaches the pacer.
// The panel is see-through glass and the figure must fill its whole height, so those two Figure
// options are ours, not the AI's. (CSS also forces the height, but a background colour is painted
// by the 3D scene itself, so CSS cannot override it: the option has to be removed from the text.)

/** Only a Figure statement is touched. */
const FIGURE = /^\s*\$?\w+\s*=\s*Figure\(/;

/** The options object is the last `{...}` before the closing bracket: `..., {tilt: 20})`. */
const TRAILING_OPTIONS = /,\s*\{([^{}]*)\}\s*\)\s*$/;

/** A value: a quoted string (may contain commas) or a bare word. */
const VALUE = String.raw`(?:"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|[^,}\s]+)`;

/** One unwanted `key: value` entry. The key may be quoted, as in `{"background": "#000"}`. */
const UNWANTED = new RegExp(String.raw`(?<![\w$])(["']?)(?:background|height)\1\s*:\s*` + VALUE + String.raw`\s*,?\s*`, "g");

/** Only `background` is Figure's alone, so that is the one taken out of a bare `opts = {...}`. */
const BACKGROUND = new RegExp(String.raw`(?<![\w$])(["']?)background\1\s*:\s*` + VALUE + String.raw`\s*,?\s*`, "g");

/** A statement that is only an object, which a Figure can then use: `opts = {background: "#000"}`. */
const OBJECT = /^(\s*\$?\w+\s*=\s*)\{([^{}]*)\}\s*$/;

/** Returns the statement without the Figure's `background` and `height` options. */
export function cleanStatement(code: string): string {
  const object = OBJECT.exec(code);
  if (object) {
    const kept = object[2]!.replace(BACKGROUND, "");
    if (kept === object[2]) return code;
    return `${object[1]}{${kept.replace(/,\s*$/, "").trim()}}`;
  }
  if (!FIGURE.test(code)) return code;
  return code.replace(TRAILING_OPTIONS, (_whole, inside: string) => {
    const kept = inside.replace(UNWANTED, "").replace(/,\s*$/, "").trim();
    return kept ? `, {${kept}})` : ")";
  });
}

// Generated models sometimes define a Label but omit its name from Figure.
// Only repair a single, flat, unambiguous list with a real target in it.
export function attachLabels(program: string): string {
  if (!program.includes("Label(")) return program;
  const figures = program.match(/^\s*\w+\s*=\s*Figure\(/gm);
  if (figures?.length !== 1) return program;
  const list = /^(\s*\w+\s*=\s*Figure\(\s*(?:"(?:[^"\\]|\\.)*"\s*,\s*)?\[)([\w, \t]+)\]/m;
  const figure = list.exec(program);
  if (!figure) return program;
  const names = new Set(figure[2]!.split(",").map(name=>name.trim()).filter(Boolean));
  const labels = new Set<string>();
  for (const [,name,target] of program.matchAll(/^[ \t]*(\w+)\s*=\s*Label\(\s*(\w+)\s*,/gm)) {
    if (names.has(target!) && !names.has(name!)) labels.add(name!);
  }
  if (!labels.size) return program;
  return program.replace(list, () => figure[1] + [...names,...labels].join(", ") + "]");
}
