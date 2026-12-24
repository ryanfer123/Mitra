/**
 * The one shape every AI model must have. The rest of the helper only knows ChatModel, so GPT and
 * Claude can be swapped in Settings without changing anything else.
 *
 * Besides text, a model can now ask to use tools (search the web, show a card...). The helper runs
 * the tools and calls the model again with the results, so a reply can be: some words, a tool
 * call, the tool's result, more words.
 */

/** A tool the model may use: its name, what it is for, and the JSON Schema of its input. */
export interface Tool {
  name: string;
  description: string;
  /** JSON Schema describing the input the model must send. */
  parameters: object;
}

/** What a model yields, as its last piece, when it wants tools run. */
export interface ToolCalls {
  /** Every call of that reply. `input` is undefined when the model's arguments weren't valid JSON. */
  calls: { id: string; name: string; input: unknown }[];
  /** The model's own reply, which it needs back to carry on. Only the file that made it looks inside. */
  replay: unknown;
}

export type ChatMessage =
  | {
      role: "user" | "assistant";
      content: string;
      /** Only for user messages. The model sees each caption, then its image, and `content` last. */
      images?: ChatImage[];
    }
  // One round of tool use: what the model asked for, and what each tool answered.
  | { role: "tools"; asked: ToolCalls; results: { id: string; text: string }[] };

export interface ChatImage {
  /** A JPEG file as base64 text. */
  jpeg: string;
  /** Tells the model what this image is, for example when it was taken. */
  caption: string;
}

export interface ChatModel {
  /**
   * Yields the reply piece by piece as it is written. Aborting the signal ends it quietly.
   * ToolCalls is always the last thing it yields, and holds every call of that reply.
   */
  stream(request: {
    system: string;
    messages: ChatMessage[];
    /** The tools the model may use. Always pass them when earlier messages hold tool calls. */
    tools?: Tool[];
    /** The tools stay listed but may not be used. */
    toolsOff?: boolean;
    /** How hard the model thinks first. Left out: medium, right for spoken answers. */
    effort?: "low" | "medium";
    signal: AbortSignal;
    /**
     * Called on every event from the service, also while it writes a tool's input or thinks, when
     * no text comes. The turn's silence limit uses it, so a long tool input isn't taken for a dead line.
     */
    onActivity?: () => void;
  }): AsyncIterable<string | ToolCalls>;
}
