import source from "../vendor/threejs-lang.mjs?raw";
import readme from "../vendor/README.txt?raw";
import { describe, expect, it } from "vitest";

// openui-threejs 0.1.2 fixed a Figure background colour that filled the whole shared canvas:
// clear() has to reset the clear colour, or the next full clear paints the last background.
describe("vendored renderer", () => {
  it("resets the clear colour before clearing the shared canvas", () => {
    const clear = source.slice(source.indexOf("    clear() {"), source.indexOf("    dispose() {"));
    expect(clear).toContain("renderer.setClearColor(0, 0)");
  });

  it("says which release it came from", () => {
    expect(readme).toContain("0.1.2");
  });
});
