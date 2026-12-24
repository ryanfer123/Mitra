// A narrow text-only service. No audio, desktop tools, shared chat history or client-selected URLs.
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

export function createGateway(env, request = fetch) {
  const { SUPABASE_URL: base, SUPABASE_PUBLISHABLE_KEY: apikey, SARVAM_API_KEY: provider } = env;
  if (!base?.match(/^https:\/\/[a-z0-9]+\.supabase\.co$/) || !apikey?.startsWith('sb_publishable_'))
    throw new Error('Supabase public configuration missing');
  let examples;
  let expires = 0;
  async function db(path, authorization, method = 'GET') {
    return request(base + '/rest/v1/' + path, {
      method, redirect: 'error', signal: AbortSignal.timeout(8000),
      ...(method === 'POST' ? {body: '{}'} : {}),
      headers: { apikey, 'Content-Type':'application/json', ...(authorization ? { authorization } : {}) }
    });
  }
  return createServer(async (req, res) => {
    const send = (status, body) => {
      res.writeHead(status, { 'Content-Type':'application/json', 'Cache-Control':'no-store',
        'X-Content-Type-Options':'nosniff' });
      res.end(JSON.stringify(body));
    };
    try {
      if (req.method === 'GET' && req.url === '/healthz') return send(200, { ok: true });
      if (req.method === 'GET' && req.url === '/v1/examples') {
        if (Date.now() >= expires) {
          const r = await db('examples?select=id,title,prompt&order=id&limit=20');
          if (!r.ok) return send(503, { error: 'library_unavailable' });
          examples = await r.json();
          expires = Date.now() + 60000;
        }
        return send(200, examples);
      }
      if (req.method !== 'POST' || req.url !== '/v1/ask') return send(404, { error: 'unknown_route' });
      const auth = req.headers.authorization;
      if (!/^Bearer [a-zA-Z0-9._-]{16,4096}$/.test(auth || '')) return send(401, { error: 'sign_in' });
      if (req.headers['content-type']?.split(';')[0] !== 'application/json') return send(415, {error:'json_only'});
      const chunks = [];
      let size = 0;
      for await (const part of req) {
        if ((size += part.length) > 10000) return send(413, { error:'too_long' });
        chunks.push(part);
      }
      let input;
      try { input = JSON.parse(Buffer.concat(chunks).toString()); } catch {}
      const question = typeof input?.question === 'string' ? input.question.trim() : '';
      if (!question || question.length > 2000 || Object.keys(input).length !== 1)
        return send(400, {error:'invalid_question'});
      if (!provider) return send(503, {error:'hosted_disabled'});
      // Supabase checks the JWT, membership and daily allowance atomically.
      const access = await db('rpc/reserve_answer', auth, 'POST');
      if (!access.ok) return send([401,403].includes(access.status) ? 401 : 503, {error:'access_check_failed'});
      const result = await access.json();
      if (result !== 'allowed') return send(result === 'limit' ? 429 : 403, {error:'access_denied'});
      const r = await request('https://api.sarvam.ai/v2/chat/completions', {
        method: 'POST', redirect:'error', signal: AbortSignal.timeout(30000),
        headers: { 'Content-Type':'application/json', 'api-subscription-key':provider },
        body: JSON.stringify({ model:'sarvam-105b-conversations', max_tokens:512, stream:false,
          messages:[{role:'system',content:'You are Mitra. Answer briefly in plain text in the requested language or match the question. You cannot see the desktop, take actions or browse.'},
                    {role:'user',content:question}] })
      });
      if (!r.ok) return send(502, {error:'upstream_failed'});
      const answer = (await r.json())?.choices?.[0]?.message?.content;
      if (typeof answer !== 'string' || !answer.trim()) return send(502, {error:'empty_answer'});
      send(200, {answer:answer.trim()});
    } catch {
      if (!res.headersSent) send(503, { error:'unavailable' });
    }
  });
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  createGateway(process.env).listen(Number(process.env.PORT || 10000), '0.0.0.0');
