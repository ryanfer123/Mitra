// Test the static Vercel confirmation page without a Supabase session or network.
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";

const script = readFileSync(new URL("../site/confirmation.js", import.meta.url), "utf8");
const html = readFileSync(new URL("../site/confirmed.html", import.meta.url), "utf8");

function render(suffix) {
  const location = new URL("https://mitra-mac.vercel.app/confirmed.html" + suffix);
  const nodes = { h1: { textContent: html.match(/<h1>(.*?)<\/h1>/)[1] }, p: {textContent:""} };
  let renderPage;
  const document = {
    addEventListener(name, callback) {
      assert.equal(name, "DOMContentLoaded");
      renderPage = callback;
    },
    querySelector(selector) { return nodes[selector]; },
  };
  const history = {
    replaceState(state, title, destination) {
      assert.deepEqual([state,title,destination],[null, "", "/confirmed.html"]);
      location.href = new URL(destination, location);
    },
  };
  runInNewContext(script, { document, location, history, URLSearchParams });
  assert.equal(location.href, "https://mitra-mac.vercel.app/confirmed.html");
  renderPage?.();
  return nodes;
}

test("the redirect is cleared before rendering any page content", () => {
  assert.ok(html.indexOf('src="/confirmation.js"') > 0);
  assert.ok(html.indexOf('src="/confirmation.js"') < html.indexOf("<body>"));
  assert.match(html, /name="referrer" content="no-referrer"/);
  const page = render("#type=signup&access_token=sample");
  assert.equal(page.h1.textContent, "Email confirmed");
  assert.match(page.p.textContent, /Settings → Cloud/);
});

test("direct and incomplete links never indicate success", () => {
  for (const url of ["", "#type=signup", "#access_token=sample", "#type=recovery&access_token=sample"]) {
    assert.equal(render(url).h1.textContent, "Confirm your email");
  }
});

test("errors override success and never echo server-provided messages", () => {
  for (const url of ["?error_code=otp_expired", "#error=access_denied", "?error_description=untrusted#type=signup&access_token=sample"]) {
    const page = render(url);
    assert.match(page.h1.textContent, /no longer valid/);
    assert.doesNotMatch(page.p.textContent, /untrusted|access_token|sample/);
  }
});
