// vitest.config.ts: tells the test runner where our tests live.
// Everything under test is plain TypeScript (no browser needed), so Node is enough.
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: { include: ["test/**/*.test.ts"], environment: "node" },
});
