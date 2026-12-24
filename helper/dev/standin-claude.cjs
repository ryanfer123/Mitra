#!/usr/bin/env node
// Use: ln -s "$PWD/dev/standin-claude.cjs" "$HOME/.local/bin/claude" in a made-up home, then run dev/try-robots.ts with FIEVER_TEST_SKIP_SIGNIN=1.
// A stand-in for Claude Code, for testing Fiever's robots where Claude Code can't sign in. It does
// small real work from the task's words, runs the real tests, and prints Claude Code's events.
const { execSync } = require("node:child_process");
const fs = require("node:fs");
const say = (e) => process.stdout.write(JSON.stringify(e) + "\n");
const wait = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
let prompt = ""; try { prompt = fs.readFileSync(0, "utf8"); } catch {}
const id = "s" + process.pid;
say({ type: "system", subtype: "init", session_id: id });
let n = 0;
const tool = (name, input) => { const t = "t" + ++n; say({ type: "assistant", session_id: id, message: { content: [{ type: "tool_use", id: t, name, input }] } }); return t; };
const write = (file, text) => { wait(1500); tool("Write", { file_path: file }); fs.writeFileSync(file, text); };
const bash = (command) => { wait(1500); const t = tool("Bash", { command }); let ok = true; try { execSync(command, { stdio: "ignore" }); } catch { ok = false; } say({ type: "user", session_id: id, message: { content: [{ type: "tool_result", tool_use_id: t, is_error: !ok }] } }); return ok; };
let summary, test;
if (/celsius/i.test(prompt)) {
  write("convert.py", "import sys\n\ndef c_to_f(c):\n    return c * 9 / 5 + 32\n\nif __name__ == '__main__':\n    print(c_to_f(float(sys.argv[1])))\n");
  write("test_convert.py", "import unittest\nfrom convert import c_to_f\n\nclass T(unittest.TestCase):\n    def test_freezing(self):\n        self.assertEqual(c_to_f(0), 32)\n    def test_boiling(self):\n        self.assertEqual(c_to_f(100), 212)\n\nif __name__ == '__main__':\n    unittest.main()\n");
  test = "python3 -m unittest test_convert"; bash(test);
  summary = "Made convert.py, which turns Celsius into Fahrenheit, with two tests that pass.";
} else if (/palindrome/i.test(prompt)) {
  write("palindrome.js", "export function isPalindrome(word) {\n  const w = word.toLowerCase().replace(/[^a-z0-9]/g, '');\n  return w === [...w].reverse().join('');\n}\n");
  write("palindrome.test.js", "import { test } from 'node:test';\nimport assert from 'node:assert';\nimport { isPalindrome } from './palindrome.js';\ntest('racecar', () => assert.ok(isPalindrome('Racecar')));\ntest('hello', () => assert.ok(!isPalindrome('hello')));\n");
  write("package.json", '{ "type": "module", "scripts": { "test": "node --test" } }\n');
  test = "node --test"; bash(test);
  summary = "Wrote isPalindrome in palindrome.js, with tests for a palindrome and a plain word.";
} else {
  write("index.html", "<!doctype html><title>Sunny Cups Lemonade</title><style>body{font-family:system-ui;background:#fff6c2;text-align:center;padding:4rem}</style><h1>Sunny Cups Lemonade</h1><p>Fresh squeezed, 50 cents a cup.</p>\n");
  summary = "Built a one page site for Sunny Cups Lemonade in index.html.";
}
wait(800);
say({ type: "result", subtype: "success", session_id: id, result: `Done. ${JSON.stringify({ status: "done", summary, ...(test ? { testCommand: test } : {}) })}` });
