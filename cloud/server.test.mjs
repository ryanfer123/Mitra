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
