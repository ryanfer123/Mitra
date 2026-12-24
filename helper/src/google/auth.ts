/**
 * Signs in to Google for Gmail, and gives a fresh access token when one is needed.
 *
 * Where it fits: google/gmail.ts asks it for a token before each request. The client ID and secret
 * come from the .env file (Jai's own Google Cloud app, see docs/gmail-setup.md). The long-lived
 * "refresh token" is kept in the macOS Keychain, never in a file.
 *
 *   first use ──▶ no refresh token ──▶ open Google's sign-in page in the browser
 *                                       ──▶ Google sends the browser back to 127.0.0.1 with a code
 *                                       ──▶ code + PKCE verifier ──▶ refresh token ──▶ Keychain
 *   later     ──▶ refresh token ──▶ access token (kept until a minute before it runs out)
 *
 * Permissions asked for: read mail, and write drafts. Mitra's code never sends mail.
 */
import { createHash, randomBytes } from "node:crypto";
import { createServer, type Server } from "node:http";

const REVOKE_URL = "https://oauth2.googleapis.com/revoke";

export const SCOPES = ["https://www.googleapis.com/auth/gmail.readonly", "https://www.googleapis.com/auth/gmail.compose"];
const AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
/** How long the sign-in page may stay open before Mitra stops waiting. */
export const SIGN_IN_WAIT_MS = 5 * 60_000;

/** Where the refresh token lives. The Mac's Keychain in the app; a variable in tests. */
export interface SecretStore {
  get(): Promise<string | undefined>;
  set(value: string | undefined): Promise<void>;
}

export class GoogleProblem extends Error {
  readonly problem: "not_set_up" | "signing_in" | "signed_out" | "unavailable";
  constructor(problem: "not_set_up" | "signing_in" | "signed_out" | "unavailable") {
    super(problem);
    this.problem = problem;
  }
}

export interface GoogleAuth {
  /** A token for one request. Throws GoogleProblem when there is none yet. */
  accessToken(signal: AbortSignal): Promise<string>;
  /** Forget the account (the user asked to disconnect). */
  signOut(): Promise<void>;
  /** Google refused this access token: don't hand it out again. */
  forget?(token: string): void;
  /**
   * Settings > Accounts > Gmail > Disconnect: revoke Mitra's access at Google (best effort), then forget the
   * account here. True if Google confirmed the revoke.
   */
  disconnect?(): Promise<boolean>;
}

export function createGoogleAuth(deps: {
  clientId: () => string | undefined;
  clientSecret: () => string | undefined;
  secrets: SecretStore;
  /** Opens a web page in the user's browser. */
  openUrl: (url: string) => void;
  fetch?: typeof fetch;
  now?: () => number;
}): GoogleAuth {
  const doFetch = deps.fetch ?? fetch;
  const now = deps.now ?? Date.now;
  let cached: { token: string; until: number } | undefined;
  let signingIn: Promise<void> | undefined;

  async function exchange(body: Record<string, string>, signal: AbortSignal) {
    let response: Response;
    try {
      response = await doFetch(TOKEN_URL, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams(body).toString(),
        signal,
      });
    } catch {
      signal.throwIfAborted();
      throw new GoogleProblem("unavailable");
    }
    const answer = (await response.json().catch(() => ({}))) as {
      access_token?: string; expires_in?: number; refresh_token?: string; error?: string;
    };
    if (!response.ok || !answer.access_token) {
      // invalid_grant: the user removed Mitra's access, or the token is too old.
      if (answer.error === "invalid_grant") throw new GoogleProblem("signed_out");
      throw new GoogleProblem("unavailable");
    }
    cached = { token: answer.access_token, until: now() + Math.max(0, (answer.expires_in ?? 3600) - 60) * 1000 };
    return answer;
  }

  /** Open the sign-in page and wait, in the background, for Google to send the browser back. */
  function startSignIn(clientId: string, clientSecret: string): Promise<void> {
    const verifier = randomBytes(32).toString("base64url");
    const challenge = createHash("sha256").update(verifier).digest("base64url");
    const state = randomBytes(16).toString("hex");
    return new Promise<void>((resolve, reject) => {
      let server: Server;
      const done = (error?: unknown) => {
        clearTimeout(timer);
        server.close();
        if (error) reject(error);
        else resolve();
      };
      const timer = setTimeout(() => done(new GoogleProblem("signed_out")), SIGN_IN_WAIT_MS);
      server = createServer((req, res) => {
        const url = new URL(req.url ?? "/", "http://127.0.0.1");
        if (url.pathname !== "/") return void res.writeHead(404).end();
        const code = url.searchParams.get("code");
        if (url.searchParams.get("state") !== state || !code) {
          res.writeHead(400, { "content-type": "text/plain" }).end("Mitra couldn't finish signing in. You can close this tab.");
          return done(new GoogleProblem("signed_out"));
        }
        const { port } = server.address() as { port: number };
        exchange(
          {
            code, client_id: clientId, client_secret: clientSecret, code_verifier: verifier,
            grant_type: "authorization_code", redirect_uri: `http://127.0.0.1:${port}`,
          },
          AbortSignal.timeout(15_000),
        )
          .then(async (answer) => {
            if (answer.refresh_token) await deps.secrets.set(answer.refresh_token);
            res.writeHead(200, { "content-type": "text/plain" }).end("Mitra is connected to Gmail. You can close this tab.");
            done();
          })
          .catch((error) => {
            res.writeHead(500, { "content-type": "text/plain" }).end("Mitra couldn't finish signing in. You can close this tab.");
            done(error);
          });
      });
      // Port 0: the system picks a free one. Only this Mac can reach it.
      server.listen(0, "127.0.0.1", () => {
        const { port } = server.address() as { port: number };
        const query = new URLSearchParams({
          client_id: clientId, redirect_uri: `http://127.0.0.1:${port}`, response_type: "code",
          scope: SCOPES.join(" "), code_challenge: challenge, code_challenge_method: "S256", state,
          access_type: "offline", prompt: "consent",
        });
        deps.openUrl(`${AUTH_URL}?${query}`);
      });
      server.on("error", (error) => done(error));
    });
  }

  return {
    async accessToken(signal) {
      if (cached && cached.until > now()) return cached.token;
      const clientId = deps.clientId()?.trim();
      const clientSecret = deps.clientSecret()?.trim();
      if (!clientId || !clientSecret) throw new GoogleProblem("not_set_up");
      const refresh = await deps.secrets.get();
      if (refresh) {
        try {
          return (await exchange({ refresh_token: refresh, client_id: clientId, client_secret: clientSecret, grant_type: "refresh_token" }, signal)).access_token!;
        } catch (error) {
          if (!(error instanceof GoogleProblem && error.problem === "signed_out")) throw error;
          await deps.secrets.set(undefined); // that token no longer works: sign in again below
        }
      }
      if (!signingIn) {
        signingIn = startSignIn(clientId, clientSecret).finally(() => (signingIn = undefined));
        signingIn.catch(() => {}); // a sign-in nobody finished is not an error anyone waits for
      }
      throw new GoogleProblem("signing_in");
    },
    async signOut() {
      cached = undefined;
      await deps.secrets.set(undefined);
    },
    forget(token) {
      if (cached?.token === token) cached = undefined;
    },
    async disconnect() {
      const refresh = await deps.secrets.get();
      const token = refresh ?? cached?.token;
      cached = undefined;
      await deps.secrets.set(undefined);
      if (!token) return false;
      try {
        // Revoking the refresh token also ends every access token made from it.
        const response = await doFetch(REVOKE_URL, {
          method: "POST",
          headers: { "content-type": "application/x-www-form-urlencoded" },
          body: new URLSearchParams({ token }).toString(),
          signal: AbortSignal.timeout(10_000),
        });
        return response.ok;
      } catch {
        return false;
      }
    },
  };
}
