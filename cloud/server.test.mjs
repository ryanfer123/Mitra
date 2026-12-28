import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createGateway } from './server.mjs';

test('published examples, quota and text isolation', async t => {
  const config = { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_fixture', SARVAM_API_KEY: 'test-only' };
  let permission = 'denied', calls = 0, loads = 0;
  const server = createGateway(config, async (url, options) => {
    if (url.includes('/examples?')) { loads++; return Response.json([{title:'Water'}]); }
    if (url.endsWith('/rpc/reserve_answer')) {
      assert.equal(options.headers.authorization, 'Bearer test-user-session');
      return Response.json(permission);
    }
    assert.equal(url,'https://api.sarvam.ai/v2/chat/completions');
    assert.equal(options.headers.authorization, undefined);
    assert.equal(JSON.parse(options.body).messages[1].content,'Why?');
    calls++;
    return Response.json({choices:[{message:{content:'Because.'}}]});
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(()=>server.close());
  const base = 'http://127.0.0.1:' + server.address().port;
  const ask = (question='Why?',extra={},auth=true) => fetch(base+'/v1/ask',{method:'POST',
    headers:{'Content-Type':'application/json',...(auth?{authorization:'Bearer test-user-session'}:{})},
    body:JSON.stringify({question,...extra})});
  for(let i=0;i<2;i++) assert.equal((await (await fetch(base+'/v1/examples')).json())[0].title,'Water');
  assert.equal(loads,1);
  assert.equal((await ask('Why?',{},false)).status,401);
  assert.equal((await ask('Why?',{audio:'no'})).status,400);
  assert.equal((await ask('x'.repeat(2001))).status,400);
  assert.equal((await ask('x'.repeat(15000))).status,413);
  assert.equal((await ask()).status,403);
  permission='limit';
  assert.equal((await ask()).status,429);
  assert.equal(calls,0);
  permission='allowed';
  assert.deepEqual(await (await ask()).json(),{answer:'Because.'});
  assert.equal(calls,1);
});

async function streamingFixture(t) {
  const config = { SUPABASE_URL:'https://example.supabase.co', SUPABASE_PUBLISHABLE_KEY:'sb_publishable_fixture', SARVAM_API_KEY:'test-only' };
  const state = {reserved:0, calls:0, permission:'allowed'};
  const server = createGateway(config, async (url, options) => {
    if (url.endsWith('/rpc/reserve_answer')) {
      state.reserved++;
      assert.equal(options.headers.authorization, 'Bearer test-user-session');
      return Response.json(state.permission);
    }
    state.calls++;
    assert.equal(options.headers.authorization, undefined);
    assert.equal(JSON.parse(options.body).stream, true);
    state.signal = options.signal;
    return new Response(new ReadableStream({start(controller) { state.output = controller; }}));
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => {server.closeAllConnections(); server.close();});
  state.ask = () => fetch('http://127.0.0.1:' + server.address().port + '/v1/ask', {
    method:'POST', headers:{authorization:'Bearer test-user-session', 'Content-Type':'application/json', Accept:'application/x-ndjson'},
    body: JSON.stringify({question:'Why?'}), signal: AbortSignal.timeout(5000)
  });
  state.write = content => {
    const data = JSON.stringify({choices:[{delta:{content,reasoning_content:'private'}}]});
    // Split the UTF-8 stream inside code points and SSE delimiters.
    for (const byte of Buffer.from('data: '+data+'\r\n\r\n')) state.output.enqueue(Uint8Array.of(byte));
  };
  return state;
}

async function waitUntil(ready) {
  for (let i=0; i<200 && !ready(); i++) await new Promise(resolve => setTimeout(resolve, 10));
  assert.ok(ready());
}

test('streaming still enforces membership and allowance before generation', async t => {
  const s = await streamingFixture(t);
  s.permission='denied';
  assert.equal((await s.ask()).status,403);
  s.permission='limit';
  assert.equal((await s.ask()).status,429);
  assert.equal(s.calls,0);
});

test('first complete sentence reaches the caller while generation is paused', async t => {
  const s = await streamingFixture(t);
  const pending = s.ask();
  await waitUntil(() => s.output);
  s.write('Dr. Rao measured 3.');
  s.write('5 litres. यह');
  const response = await pending;
  assert.equal(response.headers.get('content-type'),'application/x-ndjson');
  const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
  let first = '';
  while (!first.includes('\n')) first += (await reader.read()).value;
  assert.deepEqual(JSON.parse(first), {text:'Dr. Rao measured 3.5 litres. '});
  s.write(' सही है।');
  s.output.enqueue(Buffer.from('data: [DONE]\n\n'));
  let tail = '';
  for (;;) {
    const {done,value} = await reader.read();
    if (done) break;
    tail += value;
  }
  assert.deepEqual(tail.trim().split('\n').map(line => JSON.parse(line)), [{text:'यह सही है।'},{done:true}]);
  assert.equal(s.reserved,1);
  assert.equal(s.calls,1);
});

test('a short reply without punctuation is delivered once at the stop event', async t => {
  const s = await streamingFixture(t);
  const pending = s.ask();
  await waitUntil(() => s.output);
  s.write('मुंबई');
  s.output.enqueue(Buffer.from('data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n'));
  const records = (await (await pending).text()).trim().split('\n').map(line => JSON.parse(line));
  assert.deepEqual(records, [{text:'मुंबई'}, {done:true}]);
  assert.equal(s.reserved, 1);
  assert.equal(s.calls, 1);
});

test('provider reasoning alone never becomes an answer', async t => {
  const s = await streamingFixture(t);
  const pending = s.ask();
  await waitUntil(() => s.output);
  s.write('');
  s.output.enqueue(Buffer.from('data: [DONE]\n\n'));
  const response = await pending;
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), {error:'unavailable'});
});

test('a broken stream is not reported as complete or retried', async t => {
  const s = await streamingFixture(t);
  const pending = s.ask();
  await waitUntil(() => s.output);
  s.write('First sentence. Unfinished');
  s.output.close();
  const records = (await (await pending).text()).trim().split('\n').map(line=>JSON.parse(line));
  assert.deepEqual(records,[{text:'First sentence. '},{error:'incomplete'}]);
  assert.equal(s.reserved,1);
  assert.equal(s.calls,1);
});

test('client cancellation stops provider work', async t => {
  const s = await streamingFixture(t);
  const pending = s.ask();
  await waitUntil(() => s.output);
  s.write('First sentence. Next');
  await (await pending).body.cancel();
  await waitUntil(() => s.signal.aborted);
  s.output.close();
});
