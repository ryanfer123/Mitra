// pacer.test.ts: checks the Pacer (src/pacer.ts) with a fake clock, so no test ever waits.
// The Pacer decides WHEN each drawn part may appear, in time with the spoken sentence.
import { describe, expect, it } from "vitest";
import { parseReply } from "../dev/replies.ts";
import { Pacer, type Clock } from "../src/pacer.ts";

/** A clock we move by hand: advance(500) runs every timer due in the next 500 ms. */
function fakeClock() {
  let now = 0;
  let nextId = 1;
  const timers = new Map<number, { at: number; fn: () => void }>();
  const clock: Clock = {
    setTimeout(fn, ms) {
      const id = nextId++;
      timers.set(id, { at: now + ms, fn });
      return id;
    },
    clearTimeout(id) {
      timers.delete(id as number);
    },
  };
  function advance(ms: number) {
    const end = now + ms;
    for (;;) {
      const due = [...timers.entries()].filter(([, t]) => t.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      timers.delete(due[0]);
      now = due[1].at;
      due[1].fn();
    }
    now = end;
  }
  return { clock, advance, pending: () => timers.size };
}

/** A Pacer wired to a recorder: `shown` has every show() call, `program()` the latest text. */
function setup() {
  const fake = fakeClock();
  const shown: { program: string; streaming: boolean }[] = [];
  let clears = 0;
  const pacer = new Pacer((program, streaming) => shown.push({ program, streaming }), fake.clock, () => clears++);
  const program = () => shown.at(-1)?.program ?? "";
  const names = () => program().split("\n").filter(Boolean).map((s) => s.split("=")[0]!.trim());
  return { ...fake, pacer, shown, program, names, cleared: () => clears };
}

describe("Pacer", () => {
  it("keeps parts hidden until their line starts", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.advance(10_000);
    expect(t.shown).toEqual([]);
  });

  it("shows the first part at once and spreads the rest evenly over the seconds", () => {
    const t = setup();
    for (const n of ["a", "b", "c", "d"]) t.pacer.draw(0, `${n} = Box(1)`);
    t.pacer.lineStarted(0, 4);
    expect(t.names()).toEqual(["a"]);
    t.advance(999);
    expect(t.names()).toEqual(["a"]);
    t.advance(1); // 1 s
    expect(t.names()).toEqual(["a", "b"]);
    t.advance(1000); // 2 s
    expect(t.names()).toEqual(["a", "b", "c"]);
    t.advance(1000); // 3 s: the last one lands before the sentence ends, not at its end
    expect(t.names()).toEqual(["a", "b", "c", "d"]);
    expect(t.pending()).toBe(0);
  });

  it("gives root and the Figure no time of their own", () => {
    const t = setup();
    t.pacer.draw(0, "root = Stack([fig])");
    t.pacer.draw(0, 'fig = Figure("Fan", [a, b])');
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.lineStarted(0, 2);
    expect(t.names()).toEqual(["root", "fig", "a"]); // both free ones plus the first real part
    t.advance(1000);
    expect(t.names()).toEqual(["root", "fig", "a", "b"]);
  });

  it("shows everything still waiting from earlier lines when a line starts", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.draw(1, "c = Box(1)");
    t.pacer.lineStarted(0, 10);
    expect(t.names()).toEqual(["a"]);
    t.pacer.lineStarted(1, 10); // the voice moved on, so b must not stay hidden
    expect(t.names()).toEqual(["a", "b", "c"]);
    expect(t.shown.length).toBe(2); // one update per event, not one per part
  });

  it("shows a part that arrives after its line started at once, in order", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.lineStarted(0, 10);
    t.pacer.draw(0, "c = Box(1)"); // b is still waiting its turn: c must not jump ahead of it
    expect(t.names()).toEqual(["a", "b", "c"]);
    t.advance(10_000);
    expect(t.names()).toEqual(["a", "b", "c"]);
  });

  it("shows a part for an older line at once too", () => {
    const t = setup();
    t.pacer.lineStarted(0, 2);
    t.pacer.lineStarted(1, 2);
    t.pacer.draw(0, "late = Box(1)");
    expect(t.names()).toEqual(["late"]);
  });

  it("replaces a part defined twice with the newest definition", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "a = Box(2)");
    t.pacer.lineStarted(0, 1);
    expect(t.program()).toBe("a = Box(2)");
  });

  it("finish shows what is left of lines that started and drops lines that never did", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.draw(1, "c = Box(1)");
    t.pacer.lineStarted(0, 10);
    t.pacer.finish();
    expect(t.names()).toEqual(["a", "b"]);
    expect(t.shown.at(-1)?.streaming).toBe(false);
    expect(t.pending()).toBe(0);
    t.advance(60_000);
    expect(t.shown.at(-1)?.streaming).toBe(false);
    expect(t.names()).toEqual(["a", "b"]);
  });

  it("marks every show during the answer as still streaming", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.lineStarted(0, 1);
    expect(t.shown.every((s) => s.streaming)).toBe(true);
  });

  it("ignores everything after finish until start", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.lineStarted(0, 1);
    t.pacer.finish();
    const count = t.shown.length;
    t.pacer.draw(0, "z = Box(1)");
    t.pacer.lineStarted(1, 1);
    t.pacer.finish();
    expect(t.shown.length).toBe(count);
  });

  it("start cancels everything that was still waiting", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.draw(1, "c = Box(1)");
    t.pacer.lineStarted(0, 10); // b has a timer pending
    t.pacer.start();
    expect(t.pending()).toBe(0);
    const count = t.shown.length;
    t.advance(60_000);
    t.pacer.lineStarted(1, 1);
    expect(t.shown.length).toBe(count);
  });

  it("copes with a missing or silly duration by showing the line's parts at once", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.lineStarted(0, Number.NaN);
    expect(t.names()).toEqual(["a", "b"]);
  });

  it("ignores a second start of the same line", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.lineStarted(0, 4);
    t.pacer.lineStarted(0, 4);
    t.advance(2000);
    expect(t.names()).toEqual(["a", "b"]);
    expect(t.shown.length).toBe(2);
  });
});

describe("a second answer", () => {
  /** A finished drawing of two parts. */
  function drawn() {
    const t = setup();
    for (const code of ["root = Stack([fig])", 'fig = Figure("Motor", [a, b])', "a = Box(1)", "b = Box(1)"]) t.pacer.draw(0, code);
    t.pacer.lineStarted(0, 1);
    t.pacer.finish();
    t.pacer.start();
    return t;
  }

  it("changes only the parts it names, when their sentence starts", () => {
    const t = drawn();
    const count = t.shown.length;
    t.pacer.draw(0, "b = Box(2)");
    expect(t.shown.length).toBe(count); // not before the voice says so
    t.pacer.lineStarted(0, 1);
    expect(t.program()).toBe('root = Stack([fig])\nfig = Figure("Motor", [a, b])\na = Box(1)\nb = Box(2)');
    expect(t.cleared()).toBe(0);
    t.pacer.finish();
    expect(t.shown.at(-1)).toEqual({ program: t.program(), streaming: false });
  });

  it("can add a part, and a third answer still sees every earlier change", () => {
    const t = drawn();
    t.pacer.draw(0, 'fig = Figure("Motor", [a, b, c])');
    t.pacer.draw(0, "c = Box(1)");
    t.pacer.lineStarted(0, 1);
    t.pacer.finish();
    t.pacer.start();
    t.pacer.draw(0, "a = Box(3)");
    t.pacer.lineStarted(0, 1);
    expect(t.program()).toBe('root = Stack([fig])\nfig = Figure("Motor", [a, b, c])\na = Box(3)\nb = Box(1)\nc = Box(1)');
  });

  it("replaces the drawing when it starts with root, and keeps the old one until then", () => {
    const t = drawn();
    t.pacer.draw(0, "root = Stack([fig])");
    t.pacer.draw(0, "n = Box(1)");
    expect(t.cleared()).toBe(0);
    t.pacer.lineStarted(0, 1);
    expect(t.cleared()).toBe(1);
    expect(t.names()).toEqual(["root", "n"]);
  });

  it("leaves the old drawing alone when it is interrupted before anything appeared", () => {
    const t = drawn();
    const count = t.shown.length;
    t.pacer.draw(0, "root = Stack([fig])");
    t.pacer.finish();
    expect(t.shown.length).toBe(count);
    expect(t.cleared()).toBe(0);
    t.pacer.start();
    t.pacer.draw(0, "b = Box(2)");
    t.pacer.lineStarted(0, 1);
    expect(t.names()).toEqual(["root", "fig", "a", "b"]);
  });

  it("never blinks a visible part out while its new version waits", () => {
    const t = setup();
    t.pacer.draw(0, "a = Box(1)");
    t.pacer.draw(0, "b = Box(1)");
    t.pacer.lineStarted(0, 1);
    t.advance(1000);
    t.pacer.draw(2, "a = Box(2)");
    t.pacer.draw(1, "c = Box(1)");
    t.pacer.lineStarted(1, 1);
    expect(t.program()).toBe("a = Box(1)\nb = Box(1)\nc = Box(1)");
    t.pacer.lineStarted(2, 1);
    expect(t.program()).toBe("a = Box(2)\nb = Box(1)\nc = Box(1)");
  });
});

describe("Pacer with the saved real replies", () => {
  // Vite reads the four files for us: { "../../protocol/replies/heart.txt": "<text>", ... }
  const replies = import.meta.glob("../../protocol/replies/*.txt", { query: "?raw", import: "default", eager: true }) as Record<
    string,
    string
  >;
  const files = Object.keys(replies);

  it("finds the four replies", () => {
    expect(files.length).toBe(4);
  });

  for (const file of files) {
    it(`${file}: playing it sentence by sentence ends with every statement, once`, () => {
      const lines = parseReply(replies[file]!);
      const all = lines.flatMap((l) => l.draws);
      expect(all.length).toBeGreaterThan(8);
      expect(lines.every((l) => l.say === "" || !/^\$?\w+\s*=\s*[A-Z]\w*\(/.test(l.say))).toBe(true);

      const t = setup();
      lines.forEach((l, i) => l.draws.forEach((d) => t.pacer.draw(i, d)));
      lines.forEach((l, i) => {
        t.pacer.lineStarted(i, 3);
        t.advance(3000);
      });
      t.pacer.finish();
      expect(t.program().split("\n")).toEqual(all);
      expect(t.shown.at(-1)?.streaming).toBe(false);
      expect(t.pending()).toBe(0);
    });
  }
});

describe("early visuals", () => {
  it.each([
    'RainCycle("en")', 'Phrase("Hi","नमस्ते","Hindi","hi-IN")', 'Pathway("Flow",[])',
    'Weather(1,"Mumbai",29,31,"Clear","sun",[])', 'News(1,"Title","Source",null,"Text")',
    'Video(1,"Name","Source",null)', 'Place(1,"Park","Address",null,null,null,null)',
    'Map(1,"Mumbai")', 'Day(1,"Morning","Plan",[])',
  ])("opens %s before slow narration", (component) => {
    const t = setup();
    t.pacer.draw(0,"root = Stack([panel])");
    t.pacer.draw(0,"panel = "+component);
    expect(t.pacer.preview()).toBe(true);
    t.pacer.lineStarted(0, 4);
    expect(t.shown).toHaveLength(1);
  });
  it("keeps a later forecast hidden until its own sentence starts", () => {
    const t = setup();
    t.pacer.draw(0, "root = Stack([a,b])");
    t.pacer.draw(0, 'a = Map(1,"Mumbai")');
    expect(t.pacer.preview()).toBe(true);
    t.pacer.draw(1, 'b = Weather(2,"Mumbai",29,31,"Clear","sun",[])');
    expect(t.pacer.preview()).toBe(false);
    t.pacer.lineStarted(0, 3);
    expect(t.names()).toEqual(["root", "a"]);
    t.pacer.lineStarted(1, 3);
    expect(t.names()).toEqual(["root", "a", "b"]);
  });
  it("previews a table only when its data arrives, without replay on speech", () => {
    const t = setup();
    t.pacer.draw(0, "root = Stack([data])");
    expect(t.pacer.preview()).toBe(false);
    t.pacer.draw(0, 'data = Table([Col("Type", ["One"])])');
    expect(t.pacer.preview()).toBe(true);
    expect(t.names()).toEqual(["root", "data"]);
    t.pacer.lineStarted(0, 3);
    expect(t.shown).toHaveLength(1);
  });
  it("previews one solid while later labels still wait for their sentence", () => {
    const t = setup();
    t.pacer.draw(1, 'root = Figure("Parts", [a, b])');
    t.pacer.draw(1, "a = Sphere(1)");
    expect(t.pacer.preview()).toBe(true);
    t.pacer.draw(2, 'b = Label(a, "Core")');
    expect(t.pacer.preview()).toBe(false);
    t.pacer.lineStarted(1, 1);
    expect(t.names()).toEqual(["root","a"]);
    t.pacer.lineStarted(2, 1);
    expect(t.names()).toEqual(["root","a","b"]);
  });
  it("never advances edits, late cards or an interrupted turn", () => {
    const t = setup();
    t.pacer.draw(0, "data = Table([])");
    expect(t.pacer.preview()).toBe(false);
    t.pacer.start();
    t.pacer.draw(2, "root = Table([])");
    expect(t.pacer.preview()).toBe(false);
    t.pacer.finish();
    expect(t.pacer.preview()).toBe(false);
    expect(t.shown).toEqual([]);
  });
});

it("settles a previewed model on interruption and repaints it before speech", () => {
  const t = setup();
  t.pacer.draw(0, 'root = Figure("Water", [center, atom])');
  t.pacer.draw(0, 'center = Sphere(1, [0,0,0], "paint:#FF0000")');
  expect(t.pacer.preview()).toBe(true);
  t.pacer.draw(0, 'atom = Sphere(1, [1,0,0], "paint:#FFFFFF")');
  t.pacer.finish();
  expect(t.names()).toEqual(["root","center","atom"]);
  t.pacer.start();
  t.pacer.draw(0, 'center = Sphere(1, [0,0,0], "paint:#0000FF")');
  expect(t.pacer.preview()).toBe(true);
  t.pacer.draw(0, 'atom = Sphere(2, [1,0,0], "paint:#FF0000")');
  expect(t.pacer.preview()).toBe(false);
});

it.each(["Conversion", "WorldClock"])("shows %s before the first spoken sentence", component => {
  const t = setup();
  t.pacer.draw(0, "root = Stack([unit])");
  t.pacer.draw(0, `unit = ${component}("1", "km", "mi")`);
  expect(t.pacer.preview()).toBe(true);
  expect(t.names()).toEqual(["root", "unit"]);
});
