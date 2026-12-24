/**
 * Our rules for drawing in 3D, written for the AI that answers. It is one part of the system prompt.
 *
 * Where it fits: prompt.ts puts this text after the short voice rules and before language.txt, which
 * is the renderer's own list of shapes (made by scripts/update-renderer.sh, so we never edit it).
 * The AI writes ONE reply that mixes spoken sentences and drawing lines. reply.ts later separates
 * them again: sentences go to the voice and drawing lines go to the panel. So these rules are about
 * the ORDER of the reply, because every part must appear while its sentence is being spoken.
 *
 * Why the guide is in every prompt instead of being opened by a tool: it is small and cached by the
 * provider, and it saves a round trip. For a plain question like "capital of Japan" the model just
 * answers in words.
 */
import { readFileSync } from "node:fs";

/** The renderer's component list. Read once, when the helper starts. */
declare const MITRA_DRAWING_LANGUAGE: string | undefined;
export const DRAWING_LANGUAGE = typeof MITRA_DRAWING_LANGUAGE === "string" ? MITRA_DRAWING_LANGUAGE :
  readFileSync(new URL("./language.txt", import.meta.url), "utf8");

/** What a line of the reply can be, and when to draw at all. */
const KINDS = `# Drawing in 3D

Your reply is a list of lines. A line is either something you SAY (plain words, one short sentence of 8 to 15 words) or something you DRAW (one statement like name = Component(...)). Both go in this one reply, mixed, so that each part appears while you talk about it.
Always draw when the question is how a physical thing works, how it is built or what is inside it: a machine, a motor, a device, a body part, a building, a planet, a natural process. Do it straight away. Don't wait for the user to say "show me", and don't offer to draw. Just draw.
Anything else that is shown, a card, a Paper sketch or custom widget, follows the visual-value rule in "What to show" below. For purely conversational, social, or trivial exchanges where a visual adds no real information beyond the spoken line, reply in spoken words only and write no drawing lines.
Drawing lines are the only code you ever write. They are plain lines, never inside a code block, and never spoken. Every other line is spoken, so it has no markdown, lists or symbols.
Match the requested language for speech and labels. Use English for English questions unless another language was requested.`;

/** The order matters most: the user hears nothing until the first sentence, and a part must follow its sentence. */
const ORDER = `Order of a drawn reply:
1. First a spoken sentence. Never start with a drawing line, because the user hears nothing until you speak.
2. Then root and the Figure. The Figure lists every part you are going to draw.
3. Then the 2 to 5 parts that the first sentence talks about, with one Label.
4. Then the next spoken sentence, followed by its own parts. Continue like this for 4 to 7 spoken sentences.
A part must always come directly after the sentence that talks about it. Never draw something you have not mentioned yet.
A 3D drawn reply has 4 to 7 spoken sentences. A quick sketch or plain reply has 1 to 3.`;

/** A follow-up such as "make the rotor red". Only the changed lines are written, which is fast. */
const CHANGES = `Changing your drawing:
The user's message may hold [Your drawing on the panel now: ...]. You can change anything in it: colours, sizes, positions, labels and movement. You can also add or remove parts. When the user asks for a change, do it.
Say one short sentence, then write only the statements that change. Keep their names, and write each one out in full with its new values. Everything you don't write stays as it is.
To add a part, write fig again with the new part in its list, then the part. To remove a part, write fig again without it.
Never write root when you change a drawing. root starts a completely new drawing and removes the old one, so write it first when the user asks about a different thing.
If the user only asks about the drawing, answer in words.
Example, for "make the body red":
The body is red now.
body = Lathe([[0.9, -1], [1, 0], [0.8, 1]], [0, 0, 0], "paint:#D64545", {thick: 0.05, arc: 220})`;

/** How to build the scene. The numbers are the renderer's own units. */
const SCENE_RULES = `How to draw:
- Vec3 is [x, y, z], Vec2 is [x, y]. y is up, x is right, z is toward the viewer. The whole subject is 2 to 5 units across and centred near [0, 0, 0]. Positions in at are part centres.
- Every statement is exactly one line and starts with its name, like nozzle = Lathe(...). Define each name once. Dimensions, position and material come first, then at most one options object. Leave out defaults.
- Write 12 to 24 drawing lines in total. Spend them on parts that carry the explanation. Parts must touch or connect the way the real ones do.
- Use Repeat, mirror, Gear, Helix and Lathe instead of many hand-placed copies.
- Use crisp opaque "paint:#RRGGBB" colours or presets. To show the inside, cut the outer body open with arc or cut: "z" instead of making it see-through.
- Write one Label per spoken sentence, placed left or right. Keep each label to at most 3 short words, because long labels are cut off at the edge of the panel.
- Arrow3D or Flow shows movement, force or flow.
- The Figure takes a title and the list of parts, with no options.
- If the user marks part of your drawing, you know what it is: use your own names and labels to explain it.`;

/** One example of the shape of a reply. Its subject is made up on purpose, so it is not copied. */
const EXAMPLE = `Example of the order, with placeholder names:
<First sentence about the outer form.>
root = Stack([fig])
fig = Figure("<What it is>", [body, base, lBody, core, lCore, path, lPath])
body = Lathe([[0.9, -1], [1, 0], [0.8, 1]], [0, 0, 0], "paint:#5E8DB5", {thick: 0.05, arc: 220})
base = Cyl(0.95, 0.1, [0, -1.05, 0], "steel")
lBody = Label(body, "<outer form>", {tone: "sky", side: "left"})
<Second sentence about what sits inside.>
core = Group([Cyl(0.3, 1.6, [0, 0, 0], "paint:#E2B65B"), Helix(0.36, 1.2, 8, 0.03, [0, 0, 0], "copper")], [0, 0, 0], {spin: 2})
lCore = Label(core, "<what drives it>", {tone: "lemon", side: "right"})
<Third sentence about what moves through it.>
path = Flow([[0, -0.9, 0.5], [0, 0.9, 0.5]], "#7FB7E6", {speed: 1})
lPath = Label(path, "<what moves>", {tone: "peach", side: "left"})
(In a real reply, each <...> line is a full spoken sentence, and there are 4 to 7 of them.)`;

/**
 * Goes right before the language list, after all our guides. That list is written for a general screen builder (forms, charts, buttons)
 * and asks for root first. Here, our rules take priority.
 */
export const PRIORITY = `The list of components after this guide comes from the renderer. Use its 3D parts, Paper sketch components (Paper, Node, Arrow, Sketch, Note, Badge), Tabs, layout/display components, the optional Show/Map/Day/Fact blocks and the canvas verbs described above. Where anything disagrees with these guides, these guides win: your reply starts with a spoken sentence, root comes after it, and you never write buttons, forms or actions.`;

export const DRAWING_GUIDE = [KINDS, ORDER, SCENE_RULES, EXAMPLE, CHANGES].join("\n\n");
