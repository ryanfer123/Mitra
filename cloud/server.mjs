// A narrow text-only service. No audio, desktop tools, shared chat history or client-selected URLs.
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

const streamType = 'application/x-ndjson';
const sentences = new Intl.Segmenter('en', {granularity:'sentence'});

// Only forward spoken content. Never expose provider metadata or reasoning.
async function* replyText(body) {
  let buffer = '';
  for await (const chunk of body.pipeThrough(new TextDecoderStream())) {
    buffer += chunk;
    if (buffer.length > 262144) throw new Error('oversized event');
    let end;
    while ((end = buffer.indexOf('\n')) !== -1) {
      const line = buffer.slice(0, end).trim();
      buffer = buffer.slice(end + 1);
      if (!line.startsWith('data:')) continue;
      const data = line.slice(5).trim();
      if (data === '[DONE]') return;
      const event = JSON.parse(data);
      if (event.error) throw new Error('provider error');
      const choice = event.choices?.[0];
      if (!choice) continue;
      const text = choice.delta?.content;
      if (typeof text === 'string' && text) yield text;
      if (choice.finish_reason === 'stop' || choice.finish_reason === 'length') return;
      if (choice.finish_reason) throw new Error('unexpected finish');
    }
  }
  throw new Error('incomplete stream');
}

async function streamAnswer(body, res) {
  let pending = '', size = 0, sent = false;
  function emit(text) {
    if (!text.trim()) return;
    if (!sent) {
      res.writeHead(200, {'Content-Type':streamType, 'Cache-Control':'no-store, no-transform',
        'X-Accel-Buffering':'no', 'X-Content-Type-Options':'nosniff'});
      sent = true;
    }
    res.write(JSON.stringify({text}) + '\n');
  }
  for await (const text of replyText(body)) {
    if ((size += text.length) > 16384 || res.destroyed) throw new Error('stream stopped');
    pending += text;
    // Keep the last segment until there is evidence of another sentence.
    // In particular, a partial "3." may still become "3.5".
    if (!/[.!?।。！？\n]/u.test(pending)) continue;
    let cut = 0;
    for (const {index} of sentences.segment(pending)) {
      if (index && !/\b(?:Dr|Mr|Mrs|Ms|Prof|St|e\.g|i\.e)\.\s*$/i.test(pending.slice(0,index))) cut = index;
    }
    if (cut) {
      emit(pending.slice(0,cut));
      pending = pending.slice(cut);
    }
  }
  emit(pending);
  if (!sent) throw new Error('empty stream');
  res.end('{"done":true}\n');
}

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
      const stream = req.headers.accept === streamType;
      const disconnected = new AbortController();
      res.on('close', () => disconnected.abort());
      // Supabase checks the JWT, membership and daily allowance atomically.
      const access = await db('rpc/reserve_answer', auth, 'POST');
      if (!access.ok) return send([401,403].includes(access.status) ? 401 : 503, {error:'access_check_failed'});
      const result = await access.json();
      if (result !== 'allowed') return send(result === 'limit' ? 429 : 403, {error:'access_denied'});
      if (res.destroyed) return;
      const r = await request('https://api.sarvam.ai/v2/chat/completions', {
        method: 'POST', redirect:'error', signal: AbortSignal.any([disconnected.signal, AbortSignal.timeout(30000)]),
        headers: { 'Content-Type':'application/json', 'api-subscription-key':provider },
        body: JSON.stringify({ model:'sarvam-105b-conversations', max_tokens:512, stream,
          messages:[{role:'system',content:'You are Mitra. Answer briefly in plain text in the requested language or match the question. You cannot see the desktop, take actions or browse.'},
                    {role:'user',content:question}] })
      });
      if (!r.ok) return send(502, {error:'upstream_failed'});
      if (stream) return await streamAnswer(r.body, res);
      const answer = (await r.json())?.choices?.[0]?.message?.content;
      if (typeof answer !== 'string' || !answer.trim()) return send(502, {error:'empty_answer'});
      send(200, {answer:answer.trim()});
    } catch {
      if (res.destroyed) return;
      if (!res.headersSent) send(503, { error:'unavailable' });
      else res.end('{"error":"incomplete"}\n');
    }
  });
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  createGateway(process.env).listen(Number(process.env.PORT || 10000), '0.0.0.0');
