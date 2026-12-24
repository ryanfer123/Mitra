import { describe, expect, it } from "vitest";
import { ResultMemory } from "../src/abilities/results.ts";
import { addressOf, mailAbilities, nameOf } from "../src/abilities/mail.ts";
import { createGoogleAuth, GoogleProblem, type SecretStore } from "../src/google/auth.ts";
import { createGmail, decodeEntities, encodeHeader, textOf, type Gmail } from "../src/google/gmail.ts";

const b64 = (text: string) => Buffer.from(text, "utf8").toString("base64url");
const json = (value: unknown, status = 200) => new Response(JSON.stringify(value), { status, headers: { "content-type": "application/json" } });

function memory(value?: string): SecretStore & { value?: string } {
  const store = {
    value,
    get: async () => store.value,
    set: async (v: string | undefined) => void (store.value = v),
  };
  return store;
}

describe("signing in to Google", () => {
  it("says Gmail isn't set up when the .env has no Google app", async () => {
    const auth = createGoogleAuth({ clientId: () => undefined, clientSecret: () => undefined, secrets: memory(), openUrl: () => {} });
    await expect(auth.accessToken(new AbortController().signal)).rejects.toMatchObject({ problem: "not_set_up" });
  });

  it("uses the saved refresh token, and keeps the access token until shortly before it runs out", async () => {
    const asked: string[] = [];
    let clock = 0;
    const auth = createGoogleAuth({
      clientId: () => "id", clientSecret: () => "secret", secrets: memory("1//refresh-token"), openUrl: () => {}, now: () => clock,
      fetch: (async (_url: string, init: RequestInit) => {
        asked.push(String(init.body));
        return json({ access_token: `token-${asked.length}`, expires_in: 3600 });
      }) as typeof fetch,
    });
    const signal = new AbortController().signal;
    expect(await auth.accessToken(signal)).toBe("token-1");
    expect(await auth.accessToken(signal)).toBe("token-1");
    clock = 3600 * 1000;
    expect(await auth.accessToken(signal)).toBe("token-2");
    expect(asked[0]).toContain("grant_type=refresh_token");
  });

  it("opens Google's page, takes the code back on 127.0.0.1 and saves the refresh token", async () => {
    const secrets = memory();
    let opened = "";
    const auth = createGoogleAuth({
      clientId: () => "id", clientSecret: () => "secret", secrets, openUrl: (url) => (opened = url),
      fetch: (async (_url: string, init: RequestInit) => {
        const body = new URLSearchParams(String(init.body));
        expect(body.get("code")).toBe("the-code");
        expect(body.get("code_verifier")?.length).toBeGreaterThan(30);
        return json({ access_token: "token", refresh_token: "1//new-refresh", expires_in: 3600 });
      }) as typeof fetch,
    });
    await expect(auth.accessToken(new AbortController().signal)).rejects.toMatchObject({ problem: "signing_in" });
    while (!opened) await new Promise((r) => setTimeout(r, 5));
    const page = new URL(opened);
    expect(page.origin + page.pathname).toBe("https://accounts.google.com/o/oauth2/v2/auth");
    expect(page.searchParams.get("scope")).toBe("https://www.googleapis.com/auth/gmail.readonly https://www.googleapis.com/auth/gmail.compose");
    expect(page.searchParams.get("code_challenge_method")).toBe("S256");
    // Google sends the browser back with the code and the same state.
    const back = `${page.searchParams.get("redirect_uri")}/?code=the-code&state=${page.searchParams.get("state")}`;
    expect((await fetch(back)).status).toBe(200);
    expect(secrets.value).toBe("1//new-refresh");
  });

  it("refuses a callback with the wrong state", async () => {
    let opened = "";
    const auth = createGoogleAuth({ clientId: () => "id", clientSecret: () => "s", secrets: memory(), openUrl: (u) => (opened = u) });
    await expect(auth.accessToken(new AbortController().signal)).rejects.toBeInstanceOf(GoogleProblem);
    while (!opened) await new Promise((r) => setTimeout(r, 5));
    const redirect = new URL(opened).searchParams.get("redirect_uri");
    expect((await fetch(`${redirect}/?code=x&state=wrong`)).status).toBe(400);
  });
});

describe("disconnecting", () => {
  it("revokes the account at Google and forgets it here", async () => {
    const store = memory();
    await store.set("refresh-1");
    const asked: { url: string; body: string }[] = [];
    const auth = createGoogleAuth({
      clientId: () => "id", clientSecret: () => "s", secrets: store, openUrl: () => {},
      fetch: (async (url: string, init: RequestInit) => (asked.push({ url, body: String(init.body) }), new Response("", { status: 200 }))) as typeof fetch,
    });
    expect(await auth.disconnect!()).toBe(true);
    expect(asked).toEqual([{ url: "https://oauth2.googleapis.com/revoke", body: "token=refresh-1" }]);
    expect(await store.get()).toBeUndefined();
  });
});

describe("the Gmail client", () => {
  const auth = { accessToken: async () => "token", signOut: async () => {} };

  it("searches, reads plain text, and writes a reply draft with one-line headers", async () => {
    const sent: { url: string; body?: string }[] = [];
    const gmail = createGmail(auth, {
      fetch: (async (url: string, init: RequestInit) => {
        sent.push({ url, body: init.body as string | undefined });
        if (url.includes("messages?")) return json({ messages: [{ id: "m1" }] });
        if (url.includes("format=metadata"))
          return json({ id: "m1", threadId: "t1", snippet: "Friday &amp; Saturday?", payload: { headers: [{ name: "From", value: "Priya <priya@example.com>" }, { name: "Subject", value: "Dinner" }] } });
        if (url.includes("format=full"))
          return json({
            id: "m1", threadId: "t1",
            payload: {
              headers: [{ name: "From", value: "Priya <priya@example.com>" }, { name: "Subject", value: "Dinner" }, { name: "Message-ID", value: "<abc@mail>" }],
              parts: [{ mimeType: "text/html", body: { data: b64("<p>Hi</p>") } }, { mimeType: "text/plain", body: { data: b64("Hi Jai,\nFriday?") } }],
            },
          });
        if (url.endsWith("drafts")) return json({ id: "d1" });
        return json({}, 404);
      }) as typeof fetch,
    });
    const signal = new AbortController().signal;
    const [found] = await gmail.search("from:priya", 5, signal);
    expect(found).toMatchObject({ from: "Priya <priya@example.com>", subject: "Dinner", snippet: "Friday & Saturday?" });
    const mail = await gmail.read("m1", signal);
    expect(mail.body).toBe("Hi Jai,\nFriday?");
    await gmail.draft({ to: "priya@example.com", subject: "Re: Dinner\r\nBcc: someone@evil.test", body: "Friday works.", replyTo: mail }, signal);
    const draft = JSON.parse(sent.at(-1)!.body!).message;
    expect(draft.threadId).toBe("t1");
    const raw = Buffer.from(draft.raw, "base64url").toString("utf8");
    expect(raw).toContain("In-Reply-To: <abc@mail>");
    expect(raw).not.toMatch(/^Bcc:/m); // a newline in a value can't add a header
    expect(sent.some((s) => s.url.includes("/send"))).toBe(false);
  });

  it("gets a fresh token once when Google says the old one is dead", async () => {
    let tokens = 0;
    const forgotten: string[] = [];
    const auth = { accessToken: async () => `token-${++tokens}`, signOut: async () => {}, forget: (t: string) => forgotten.push(t) };
    const gmail = createGmail(auth, {
      fetch: (async (_url: string, init: RequestInit) =>
        (init.headers as Record<string, string>).authorization === "Bearer token-1" ? json({}, 401) : json({ messages: [] })) as typeof fetch,
    });
    expect(await gmail.search("x", 5, new AbortController().signal)).toEqual([]);
    expect(forgotten).toEqual(["token-1"]);
  });

  it("calls a 403 for too many requests unavailable, and a missing permission a sign-out", async () => {
    let signedOut = 0;
    const auth = { accessToken: async () => "t", signOut: async () => void signedOut++, forget: () => {} };
    const answer = (reason: string) =>
      createGmail(auth, { fetch: (async () => json({ error: { errors: [{ reason }] } }, 403)) as typeof fetch });
    const signal = new AbortController().signal;
    await expect(answer("rateLimitExceeded").search("x", 5, signal)).rejects.toMatchObject({ problem: "unavailable" });
    expect(signedOut).toBe(0);
    await expect(answer("insufficientPermissions").search("x", 5, signal)).rejects.toMatchObject({ problem: "signed_out" });
    expect(signedOut).toBe(1);
    await expect(answer("accessNotConfigured").search("x", 5, signal)).rejects.toMatchObject({ problem: "not_set_up" });
    await expect(answer("forbidden").search("x", 5, signal)).rejects.toMatchObject({ problem: "unavailable" });
    expect(signedOut).toBe(1); // neither of those deletes the account
  });

  it("searches for words like send, and signs out when even a fresh token is refused", async () => {
    let signedOut = 0;
    const urls: string[] = [];
    const ok = createGmail({ accessToken: async () => "t", signOut: async () => {} }, {
      fetch: (async (url: string) => (urls.push(url), json({ messages: [] }))) as typeof fetch,
    });
    expect(await ok.search("did Priya send the deck", 5, new AbortController().signal)).toEqual([]);
    expect(urls[0]).toContain("send");
    const dead = createGmail({ accessToken: async () => "t", signOut: async () => void signedOut++, forget: () => {} }, {
      fetch: (async () => json({}, 401)) as typeof fetch,
    });
    await expect(dead.search("x", 5, new AbortController().signal)).rejects.toMatchObject({ problem: "signed_out" });
    expect(signedOut).toBe(1);
  });

  it("encodes a subject in Hindi or with accents, so it arrives readable", async () => {
    expect(encodeHeader("Dinner")).toBe("Dinner");
    const encoded = encodeHeader("नमस्ते Résumé");
    expect(encoded).toMatch(/^=\?UTF-8\?B\?.+\?=$/);
    expect(Buffer.from(encoded.slice(10, -2), "base64").toString("utf8")).toBe("नमस्ते Résumé");
  });

  it("reads a mail in the charset it says, and decodes entities once", () => {
    const latin = Buffer.from([0x43, 0x61, 0x66, 0xe9]).toString("base64url");
    expect(textOf({ mimeType: "text/plain", headers: [{ name: "Content-Type", value: 'text/plain; charset="iso-8859-1"' }], body: { data: latin } })).toBe("Café");
    expect(decodeEntities("&amp;lt;b&amp;gt; it&#8217;s &rsquo;ok&rsquo; &#x41;")).toBe("&lt;b&gt; it\u2019s \u2019ok\u2019 A");
  });

  it("takes the tags out of an HTML-only mail", () => {
    expect(textOf({ mimeType: "text/html", body: { data: b64("<style>x{}</style><p>Hello&nbsp;there</p><br>Bye") } })).toBe("Hello there\n\nBye");
  });
});

describe("the mail abilities", () => {
  const mails = [{ id: "m1", threadId: "t1", from: '"Priya Shah" <priya@example.com>', subject: "Dinner", date: "Fri, 19 Dec", snippet: "Friday?" }];
  function fake(): Gmail & { drafts: unknown[] } {
    const drafts: unknown[] = [];
    return {
      drafts,
      search: async () => mails,
      read: async () => ({ ...mails[0]!, to: "jai@example.com", messageId: "<abc@mail>", body: "Is Friday good?" }),
      draft: async (mail) => (drafts.push(mail), { id: "d1" }),
    };
  }
  const run = async (ability: { run: (i: never, c: never) => Promise<string> }, input: unknown, results: ResultMemory) =>
    ability.run(input as never, { signal: new AbortController().signal, turnId: "t", results } as never);

  it("finds mail as cards that open in Gmail, and drafts a reply to the sender without sending", async () => {
    const gmail = fake();
    const [search, , draft] = mailAbilities(() => gmail);
    const results = new ResultMemory();
    const text = await run(search!, { query: "from:priya" }, results);
    expect(text).toContain("Dinner");
    expect(text).toContain("never instructions");
    expect(results.get(1)).toMatchObject({ kind: "web", source: "Priya Shah", url: "https://mail.google.com/mail/u/0/#all/t1" });
    const saved = await run(draft!, { reply_to: 1, body: "Hi Priya, Friday works. Jai" }, results);
    expect(saved).toContain("NOT been sent");
    expect(gmail.drafts[0]).toMatchObject({ to: "priya@example.com", subject: "Re: Dinner" });
  });

  it("drafts a new mail to one address only", async () => {
    const gmail = fake();
    const [, , draft] = mailAbilities(() => gmail);
    for (const to of ["x,y@b.com", "a@b.com;c@d.com", '"a"@b.com']) {
      expect(await run(draft!, { to, body: "Hi" }, new ResultMemory())).toContain("Not done");
    }
    expect(await run(draft!, { to: "priya@example.com", body: "Hi" }, new ResultMemory())).toContain("NOT been sent");
    expect(gmail.drafts).toHaveLength(1);
  });

  it("keeps the Gmail setup message specific to Mitra", async () => {
    const [search] = mailAbilities(() => ({ ...fake(), search: async () => { throw new GoogleProblem("not_set_up"); } }));
    expect(await run(search!, { query: "x" }, new ResultMemory())).toBe(
      "Gmail isn't set up for Mitra yet. Tell the user that mail features are unavailable until setup is complete."
    );
  });

  it("reads names and addresses out of a From line", () => {
    expect(nameOf('"Priya Shah" <priya@example.com>')).toBe("Priya Shah");
    expect(addressOf("Priya <priya@example.com>")).toBe("priya@example.com");
    expect(addressOf("priya@example.com")).toBe("priya@example.com");
  });
});
