// main.ts: the page's entry point. It creates `window.mitra`, the four functions the Mac app calls,
// and connects the pieces: Pacer (when parts may appear) -> renderer (draws them) -> guide cursor.
// Fits in: runs inside the WKWebView of the floating panel. The app calls
//   start() / draw(line, code) / lineStarted(line, seconds) / finish()
// and the page posts "ready" back once these exist. Text from the AI only ever goes to the renderer,
// never into the page as HTML or script.

import { createRenderer, type Renderer } from "../vendor/threejs-lang.mjs";
import { tagAnchors, watchAnchors, type Box } from "./anchors.ts";
import { forgetOldPhotos, setPhoto, startAnswer, watchNewestCard } from "./cards.ts";
import { createGuide } from "./guide.ts";
import { keepLabelsInside } from "./labelFit.ts";
import { library } from "./library.ts";
import { Pacer } from "./pacer.ts";
import { cleanStatement, attachLabels } from "./sanitize.ts";
import { makeSelection } from "./selection.ts";
import { enhanceAnswers } from "./comparisons.ts";
import { watchZoom } from "./zoom.ts";

/** The functions the app calls (see Tasks 3 and 5 of the plans). */
export interface MitraApi {
  /** A new answer. It may replace the drawing or change parts of it; the pacer finds out which. */
  mark(action:string): void;
  start(frameID?: number): void;
  /** One statement of the drawing, such as `fan = Cyl(0.2, 0.5)`, belonging to spoken sentence `line`. */
  draw(line: number, code: string, preview?: boolean): boolean;
  /** The voice began sentence `line`; it lasts about `seconds`. */
  lineStarted(line: number, seconds: number): void;
  /** The answer ended or was interrupted: show what is left and let the user turn the model. */
  finish(): void;
  lesson(caption: string, hindi: boolean): void;
  /**
   * A picture for the card with this number, as a `data:image/jpeg|png|webp;base64,...` URL. It may
   * come before or after its card and is kept until a new drawing replaces the old one. Anything
   * else is ignored.
   */
  photo(number: number, dataUrl: string): void;
}

declare global {
  interface Window {
    mitra?: MitraApi;
    /** Only exists inside the Mac app's web view. */
    webkit?: {
      messageHandlers?: {
        mitra?: {
          postMessage(
            message: string | { focus: string } | { frame: number } | { lessonAction: "stop" | "en" | "hi" } | { open: number } | { resize: { height: number; loneFigure: boolean } } | { anchors: Record<string, Box> },
          ): void;
        };
      };
    };
  }
}

const stage = document.getElementById("stage")!; // the renderer draws in here
const guide = createGuide(stage, document.getElementById("guide")!);
keepLabelsInside(stage); // no label is ever cut off by the panel's edge
// Tabs can mount an entirely new panel without a new model response.
stage.addEventListener("click", event => {
  if (event.target instanceof Element && event.target.closest(".oui3-tab")) {
    requestAnimationFrame(() => enhanceAnswers(stage));
  }
});
watchZoom(stage); // scroll or pinch over a 3D figure zooms it, by a sensible amount
watchNewestCard(stage); // on pages without a 3D figure, the newest card scrolls into view
tagAnchors(library); // every HTML part carries the name of its statement, for the pen
watchAnchors(stage, (anchors) => {
  try {
    window.webkit?.messageHandlers?.mitra?.postMessage({ anchors });
  } catch {
    // The app is not listening: nothing to do.
  }
});

let renderer: Renderer | null = null;
let streaming = true; // only used to decide when problems are worth a log line
let lastResize = "";
let resizeFrame = 0;
// The web view's viewport need not change when photos arrive, a step is
// collapsed or a quiz explanation wraps. Watch the intrinsic content too.
const contentObserver = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(scheduleResize);
let measuredStack: HTMLElement | null = null;

/** Tell the Mac app how tall this widget wants to be so there is no excess empty backdrop. */
function reportSize(): void {
  const root = stage.querySelector<HTMLElement>(".openui-three-root");
  if (!root) return;
  const stack = root.querySelector<HTMLElement>(":scope > .oui3-stack");
  if (stack !== measuredStack) {
    contentObserver?.disconnect();
    measuredStack = stack;
    if (stack) contentObserver?.observe(stack);
  }
  const container = stack ?? root;
  const loneFigure = container.children.length === 1 && container.children[0]!.classList.contains("oui3-figure");
  // scrollHeight includes the current viewport. Measure the stack itself so a
  // card shrinks again after moving from a narrow tile to a wider one.
  const style = !loneFigure && stack ? getComputedStyle(root) : undefined;
  const height = Math.ceil(style && stack
    ? stack.scrollHeight + parseFloat(style.paddingTop) + parseFloat(style.paddingBottom)
    : root.scrollHeight);
  if (!loneFigure && height <= 0) return;
  const key = `${loneFigure ? 1 : 0}:${height}`;
  if (key === lastResize) return;
  lastResize = key;
  try {
    window.webkit?.messageHandlers?.mitra?.postMessage({ resize: { height, loneFigure } });
  } catch {
    // The app is not listening: nothing to do.
  }
}

function scheduleResize(): void {
  if (resizeFrame) return;
  if (typeof requestAnimationFrame !== "function") {
    reportSize();
    return;
  }
  resizeFrame = requestAnimationFrame(() => {
    resizeFrame = 0;
    reportSize();
  });
}

// Keep narration in the study card's flow even when the renderer replaces its children.
// Only 3D scenes need an overlay above the zoom controls.
const lessonBar = document.getElementById("lesson");
function placeNarration(): void {
  if (!lessonBar) return;
  const card = lessonBar.hidden ? null : stage.querySelector<HTMLElement>(".study");
  const target = card ?? document.body;
  if (lessonBar.parentElement !== target) target.append(lessonBar);
  if (card || lessonBar.hidden) stage.style.removeProperty("--lesson-inset");
}

if (typeof ResizeObserver !== "undefined") {
  new ResizeObserver(() => scheduleResize()).observe(stage);
  // Spoken lines wrap differently across languages. Reserve the actual caption
  // and replay row height so a small window never draws a moving model over text.
  if (lessonBar) new ResizeObserver(() => {
    if (lessonBar.hidden || lessonBar.parentElement !== document.body) return;
    const inset = Math.ceil(window.innerHeight - lessonBar.getBoundingClientRect().top - 14);
    stage.style.setProperty("--lesson-inset", inset + "px");
    scheduleResize();
  }).observe(lessonBar);
}

/** The newest program shown, so the scene can be drawn again after the GPU resets. */
let lastProgram: string | null = null;
let pendingFrame = 0;
const mark=makeSelection(stage,()=>lastProgram ?? "",focus=>window.webkit?.messageHandlers?.mitra?.postMessage({focus}));

/** Give a program to the renderer. A scene that fails must never break the page. */
function show(program: string, isStreaming: boolean): void {
  streaming = isStreaming;
  lastProgram = program;
  try {
    // Made on first use, so the page costs nothing until there is something to draw.
    renderer ??= createRenderer(stage, {
      library, // the renderer's components plus our cards (src/library.ts)
      fontUrl: null, // no web fonts: the panel has no internet. Our CSS uses the system font.
      // Broken statements are skipped by the renderer and the rest still draws. While the answer is
      // still arriving, "problems" are normal (a Figure names parts we have not shown yet), so we
      // only note the count at the end. We never log the drawing code itself.
      onError: (errors) => {
        if (!streaming && errors.length > 0) console.warn(`[mitra] ${errors.length} statement(s) skipped`);
      },
    });
    renderer.update(attachLabels(program), isStreaming);
    if (!isStreaming) enhanceAnswers(stage);
    if (lessonBar && !lessonBar.hidden) placeNarration();
    // Two animation frames give WebKit a paint opportunity after the first content.
    if (pendingFrame && stage.querySelector(".oui3-figure, .fv-card, .fv-tile, table, canvas, .oui3-table, .oui3-card")) {
      const frame = pendingFrame;
      pendingFrame = 0;
      requestAnimationFrame(() => requestAnimationFrame(() => {
        window.webkit?.messageHandlers?.mitra?.postMessage({frame});
      }));
    }
    scheduleResize();
  } catch {
    console.error("[mitra] could not draw the scene");
  }
}

/** Remove the old scene completely, just before a new drawing takes its place. */
function clear(): void {
  mark("reset");
  forgetOldPhotos(); // photos of the old cards must not show up on the new ones
  lastResize = "";
  contentObserver?.disconnect();
  measuredStack = null;
  try {
    renderer?.dispose();
  } catch {
    console.error("[mitra] could not clean up the old scene");
  }
  renderer = null;
  stage.replaceChildren();
}

const pacer = new Pacer(show, undefined, clear);

// If macOS resets the GPU, the 3D canvas loses its context and goes blank while its labels keep
// floating. The events don't bubble, so they are caught on their way down. Saying we will handle a
// lost context lets the browser restore it; then the scene is built again from the same program,
// keeping this answer's photos.
document.addEventListener("webglcontextlost", (event) => event.preventDefault(), true);
document.addEventListener(
  "webglcontextrestored",
  () => {
    if (lastProgram === null) return;
    try {
      renderer?.dispose();
    } catch {
      // The old renderer is gone with its context: nothing more to clean up.
    }
    renderer = null;
    stage.replaceChildren();
    lastResize = "";
    show(lastProgram, streaming);
  },
  true,
);

// Dragged to a display with another pixel density, a still figure would stay blurry until something
// moved, because the renderer reads the density only when it draws a frame. A resize makes it draw.
function watchPixelDensity(): void {
  if (typeof matchMedia !== "function") return;
  const query = matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`);
  query.addEventListener?.(
    "change",
    () => {
      window.dispatchEvent(new Event("resize"));
      watchPixelDensity(); // the new density needs a query of its own
    },
    { once: true },
  );
}
watchPixelDensity();

window.mitra = {
  lesson(text, hindi) {
    if (!lessonBar) return;
    const bar = lessonBar;
    bar.hidden = false;
    placeNarration();
    const caption = document.getElementById("caption")!;
    const playback = document.getElementById("playback")!;
    const language = document.getElementById("lesson-language")!;
    const send = (lessonAction: "stop" | "en" | "hi") =>
      window.webkit?.messageHandlers?.mitra?.postMessage({ lessonAction });
    document.body.classList.add("planet");
    bar.lang = hindi ? "hi" : "en";
    stage.lang = bar.lang;
    bar.setAttribute("aria-label", hindi ? "पाठ का ऑडियो" : "Narration");
    const speaking = text.trim().length > 0;
    caption.hidden = !speaking;
    caption.textContent = speaking ? text : "";
    playback.textContent = speaking ? (hindi ? "रोकें" : "Stop") : (hindi ? "फिर सुनें" : "Replay");
    playback.onclick = () => send(speaking ? "stop" : hindi ? "hi" : "en");
    language.lang = hindi ? "en" : "hi";
    language.textContent = hindi ? "Listen in English" : "हिन्दी में सुनें";
    language.onclick = () => send(hindi ? "en" : "hi");
  },
  mark,
  start(frameID = 0) {
    pendingFrame = frameID;
    document.body.classList.remove("planet");
    stage.removeAttribute("lang");
    if (lessonBar) lessonBar.hidden = true;
    placeNarration();
    startAnswer(); // photos that arrive from now on belong to this answer
    pacer.start();
    guide.reset();
  },
  draw(line, code, preview = false) {
    if (!Number.isInteger(line) || typeof code !== "string") return false;
    pacer.draw(line, cleanStatement(code));
    return preview && pacer.preview();
  },
  lineStarted(line, seconds) {
    if (!Number.isInteger(line)) return;
    pacer.lineStarted(line, Number(seconds));
  },
  finish() {
    pacer.finish();
    guide.fadeOut();
  },
  photo(number, dataUrl) {
    setPhoto(number, dataUrl); // checks everything itself and ignores what it does not accept
  },
};

// Tell the app we are ready. In a normal browser (no `webkit`) this quietly does nothing.
try {
  window.webkit?.messageHandlers?.mitra?.postMessage("ready");
} catch {
  // The app is not listening: nothing to do.
}
