/**
 * Reads Gmail and writes drafts, through Gmail's own API. It never sends.
 *
 * Where it fits: abilities/mail.ts uses it. google/auth.ts gives the token for each request.
 */
import { GoogleProblem, type GoogleAuth } from "./auth.ts";

const API = "https://gmail.googleapis.com/gmail/v1/users/me/";
const LIMIT_MS = 10_000;

export interface MailSummary {
  id: string;
  threadId: string;
  from: string;
  subject: string;
  /** When it arrived, as the mail says it. */
  date: string;
  snippet: string;
}

export interface Mail extends MailSummary {
  to: string;
  /** The Message-ID header, so a reply joins the same conversation. */
  messageId?: string;
  /** Plain text, at most 4,000 characters. */
  body: string;
}

export interface Gmail {
  search(query: string, most: number, signal: AbortSignal): Promise<MailSummary[]>;
  read(id: string, signal: AbortSignal): Promise<Mail>;
  draft(mail: { to: string; subject: string; body: string; replyTo?: Mail }, signal: AbortSignal): Promise<{ id: string }>;
}

type Part = { mimeType?: string; body?: { data?: string }; parts?: Part[]; headers?: { name: string; value: string }[] };

export function createGmail(auth: GoogleAuth, options: { fetch?: typeof fetch } = {}): Gmail {
  const doFetch = options.fetch ?? fetch;

  /**
   * The only requests Mitra makes to Gmail: search, read one mail, save one draft. Anything else
   * (sending above all) is refused here, so "never sends" holds even if other code changes.
   */
  function allowed(path: string, method: string): boolean {
    // Only the path counts: a search such as "did Priya send the deck" is fine.
    if (/send/i.test(path.split("?")[0]!)) return false;
    if (method === "GET") return /^messages(\?|\/[^/?]+\?)/.test(path);
    return method === "POST" && path === "drafts";
  }

  async function call(path: string, signal: AbortSignal, init: RequestInit = {}, retried = false): Promise<unknown> {
    const method = (init.method ?? "GET").toUpperCase();
    if (!allowed(path, method)) throw new Error(`Mitra doesn't make this Gmail request: ${method} ${path.split("?")[0]}`);
    const token = await auth.accessToken(signal);
    let response: Response;
    try {
      response = await doFetch(API + path, {
        ...init,
        headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
        signal: AbortSignal.any([signal, AbortSignal.timeout(LIMIT_MS)]),
      });
    } catch {
      signal.throwIfAborted();
      throw new GoogleProblem("unavailable");
    }
    if (response.status === 401) {
      // The token died early (revoked, or the clock moved). Get a fresh one once.
      auth.forget?.(token);
      if (!retried) return call(path, signal, init, true);
      // A fresh token was refused too: the account no longer lets Mitra in. Sign out, so the next
      // ask opens the sign-in page instead of failing the same way.
      await auth.signOut();
      throw new GoogleProblem("signed_out");
    }
    if (response.status === 403) {
      const reason = await forbiddenReason(response);
      // Too many requests is a busy moment, not a sign-out.
      if (/rate|quota|limit/i.test(reason)) throw new GoogleProblem("unavailable");
      // The Gmail API isn't turned on in the Google Cloud project (step 3 of docs/gmail-setup.md).
      if (/accessNotConfigured|SERVICE_DISABLED|has not been used|is disabled/i.test(reason)) throw new GoogleProblem("not_set_up");
      // The user unticked a permission on Google's page: forget the account so the next ask
      // opens the sign-in page again, where they can tick it.
      if (/insufficientPermissions|SCOPE_INSUFFICIENT|insufficient.*scope/i.test(reason)) {
        auth.forget?.(token);
        await auth.signOut();
        throw new GoogleProblem("signed_out");
      }
      // Anything else (a Workspace rule, say) isn't fixed by signing in again.
      throw new GoogleProblem("unavailable");
    }
    if (!response.ok) throw new GoogleProblem("unavailable");
    return response.json();
  }

  const summary = (m: { id: string; threadId: string; snippet?: string; payload?: Part }): MailSummary => ({
    id: m.id,
    threadId: m.threadId,
    from: header(m.payload, "From"),
    subject: header(m.payload, "Subject") || "(no subject)",
    date: header(m.payload, "Date"),
    snippet: decodeEntities(m.snippet ?? ""),
  });

  return {
    async search(query, most, signal) {
      const list = (await call(`messages?${new URLSearchParams({ q: query, maxResults: String(most) })}`, signal)) as {
        messages?: { id: string }[];
      };
      const ids = (list.messages ?? []).slice(0, most).map((m) => m.id);
      const heads = "metadataHeaders=From&metadataHeaders=Subject&metadataHeaders=Date";
      return Promise.all(
        ids.map(async (id) => summary((await call(`messages/${encodeURIComponent(id)}?format=metadata&${heads}`, signal)) as never)),
      );
    },
    async read(id, signal) {
      const m = (await call(`messages/${encodeURIComponent(id)}?format=full`, signal)) as {
        id: string; threadId: string; snippet?: string; payload?: Part;
      };
      return {
        ...summary(m),
        to: header(m.payload, "To"),
        messageId: header(m.payload, "Message-ID") || header(m.payload, "Message-Id") || undefined,
        body: textOf(m.payload).slice(0, 4000),
      };
    },
    async draft({ to, subject, body, replyTo }, signal) {
      const lines = [
        `To: ${oneLine(to)}`,
        `Subject: ${encodeHeader(oneLine(subject))}`,
        ...(replyTo?.messageId ? [`In-Reply-To: ${oneLine(replyTo.messageId)}`, `References: ${oneLine(replyTo.messageId)}`] : []),
        "MIME-Version: 1.0",
        'Content-Type: text/plain; charset="UTF-8"',
        "Content-Transfer-Encoding: 8bit",
        "",
        body,
      ];
      const raw = Buffer.from(lines.join("\r\n"), "utf8").toString("base64url");
      const message = replyTo ? { raw, threadId: replyTo.threadId } : { raw };
      const made = (await call("drafts", signal, { method: "POST", body: JSON.stringify({ message }) })) as { id?: string };
      return { id: made.id ?? "" };
    },
  };
}

function header(payload: Part | undefined, name: string): string {
  const found = payload?.headers?.find((h) => h.name.toLowerCase() === name.toLowerCase());
  return found ? found.value.trim() : "";
}

/** Why Gmail said 403, such as "rateLimitExceeded" or "insufficientPermissions". */
async function forbiddenReason(response: Response): Promise<string> {
  try {
    const body = (await response.json()) as { error?: { status?: string; message?: string; errors?: { reason?: string }[] } };
    return [body.error?.errors?.[0]?.reason, body.error?.status, body.error?.message].filter(Boolean).join(" ");
  } catch {
    return "";
  }
}

/** A header with letters beyond ASCII (Hindi, accents) is sent as RFC 2047 encoded words. */
export function encodeHeader(text: string): string {
  if (/^[\x20-\x7e]*$/.test(text)) return text;
  return `=?UTF-8?B?${Buffer.from(text, "utf8").toString("base64")}?=`;
}

/** Headers must stay on one line, or a value could add headers of its own. */
function oneLine(text: string): string {
  return text.replace(/[\r\n]+/g, " ").trim();
}

/** The mail's text: its plain part if it has one, else its HTML part with the tags taken out. */
export function textOf(payload: Part | undefined): string {
  const parts: Part[] = [];
  const walk = (p: Part | undefined) => {
    if (!p) return;
    parts.push(p);
    p.parts?.forEach(walk);
  };
  walk(payload);
  const decode = (p: Part) => {
    const bytes = Buffer.from(p.body?.data ?? "", "base64url");
    const charset = /charset="?([\w.:-]+)/i.exec(header(p, "Content-Type"))?.[1];
    try {
      return new TextDecoder(charset ?? "utf-8").decode(bytes);
    } catch {
      return bytes.toString("utf8"); // a charset name nobody knows
    }
  };
  const plain = parts.find((p) => p.mimeType === "text/plain" && p.body?.data);
  if (plain) return tidy(decode(plain));
  const html = parts.find((p) => p.mimeType === "text/html" && p.body?.data);
  if (!html) return "";
  return tidy(
    decodeEntities(
      decode(html)
        .replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ")
        .replace(/<br\s*\/?>|<\/p>|<\/div>/gi, "\n")
        .replace(/<[^>]+>/g, " "),
    ),
  );
}

function tidy(text: string): string {
  return text.replace(/[ \t]+/g, " ").replace(/\n\s*\n\s*\n+/g, "\n\n").trim();
}

const NAMED: Record<string, string> = {
  nbsp: " ", amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", rsquo: "\u2019", lsquo: "\u2018",
  rdquo: "\u201d", ldquo: "\u201c", ndash: "\u2013", mdash: "\u2014", hellip: "\u2026", copy: "\u00a9",
  reg: "\u00ae", trade: "\u2122", euro: "\u20ac", pound: "\u00a3", rupee: "\u20b9", middot: "\u00b7", bull: "\u2022",
};

/** One pass, so "&amp;lt;" becomes "&lt;" and not "<". */
export function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, name: string) => {
    if (name[0] === "#") {
      const code = name[1] === "x" || name[1] === "X" ? parseInt(name.slice(2), 16) : parseInt(name.slice(1), 10);
      return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
    }
    return NAMED[name.toLowerCase()] ?? whole;
  });
}
