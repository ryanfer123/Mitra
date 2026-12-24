// threejs-lang.d.mts: hand-written types for the few things we use from the built renderer.
// Fits in: lets TypeScript check src/main.ts without reading the 400 KB vendor file.

import type { ZodObject } from "zod/v4";

/** What createRenderer gives back. */
export interface Renderer {
  /** Draw `program` (a possibly half-written openui-lang text). `isStreaming` false = finished. */
  update(program: string | null, isStreaming: boolean): void;
  /** Release everything (WebGL, listeners, DOM). Safe to call twice. */
  dispose(): void;
}

export interface RendererOptions {
  /** Which components the program may use: `threeLibrary`, or that plus our cards (src/library.ts). */
  library: Library;
  /** The hand-drawn font stylesheet. `null` loads nothing (the panel has no internet). */
  fontUrl: string | null;
  /** Called with the problems found in a program; broken statements are skipped, not fatal. */
  onError?: (errors: unknown[]) => void;
}

/** One part of the picture language, made by defineComponent. We only pass it back to `extend`. */
export interface Component {
  name: string;
}

/** How a component that is made of HTML draws itself. `I` is whatever `create` returns for one instance. */
export interface HtmlComponent<I> {
  kind: "html";
  /** Build the element(s) once. Nothing from the AI goes in yet. */
  create(): I;
  /** Called with the latest arguments (missing ones are undefined, `null` ones are null), many times. */
  update(instance: I, props: Record<string, unknown>, ctx: unknown): void;
  /** Called once when the card leaves the page. */
  dispose(instance: I): void;
  /** The element the renderer puts on the page. */
  node(instance: I): HTMLElement;
}

/** Make a component. The order of the keys in `props` is the order of the positional arguments. */
export function defineComponent<I>(config: {
  name: string;
  props: ZodObject;
  description: string;
  component: HtmlComponent<I>;
}): Component;

/** The set of components the AI may use. `extend` gives a new set with more components in it. */
export interface Library {
  extend(extension: { components: { add: { component: Component; slots?: string[] }[] } }): Library;
}

export const threeLibrary: Library;
export function createRenderer(container: HTMLElement, options: RendererOptions): Renderer;
