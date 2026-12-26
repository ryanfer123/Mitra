// library.ts: the set of components an answer may use: the renderer's own (Figure, Stack, Card,
// Table, Metric, Tag ...) plus our cards (News, Video, Place, Map, Weather, Day, Fact).
// Fits in: src/main.ts gives `library` to the renderer. `slots` says where a card may be written:
// as a child of a Stack or of a Card, like `Stack([n1, n2])`.

import { threeLibrary, type Library } from "../vendor/threejs-lang.mjs";
import { cardComponents } from "./cards.ts";
import { worldClock } from "./clock.ts";
import { conversion } from "./conversion.ts";
import { studyComponents } from "./study.ts";
import { showcaseComponents } from "./showcase.ts";

export const library: Library = threeLibrary.extend({
  components: {
    add: [...cardComponents, ...showcaseComponents, ...studyComponents, conversion, worldClock].map((component) => ({ component, slots: ["Stack.children", "Card.children"] })),
  },
});
