import test from 'node:test';
import assert from 'node:assert/strict';
import { createHandler } from './core.mjs';

const userID = '10000000-0000-4000-8000-000000000001';
const sessionID = '20000000-0000-4000-8000-000000000001';
const now = 1796864400;
const jwt = claims => `e30.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.signature`;
const token = jwt({ sub:userID, session_id:sessionID, role:'authenticated', exp:now+600 });
const publicKey = jwt({ role:'anon' });
const secretKey = jwt({ role:'service_role' });

function fixture({ variant='b', authStatus=200, authUser={id:userID}, rpcStatus=200, rpcBody, throws=false }={}) {
  const calls=[];
  const env = key => ({ SUPABASE_URL:'https://project.example.test', SUPABASE_ANON_KEY:publicKey, SUPABASE_SERVICE_ROLE_KEY:secretKey })[key];
  const fetcher = async (url,options) => {
    calls.push({url:String(url), ...options});
    if (throws) throw new Error('unavailable');
    if (String(url).endsWith('/auth/v1/user')) return Response.json(authUser,{status:authStatus});
    assert.ok(String(url).endsWith('/rest/v1/rpc/qa_entry_route'));
    return Response.json(rpcBody ?? {environment:'qa',variant},{status:rpcStatus});
  };
  return {calls,handler:createHandler({env,fetcher,now:()=>now})};
}
function request(body={bundleId:'im.seex.sao2'},headers={}) {
  return new Request('https://project.example.test/functions/v1/qa-routing',{
    method:'POST',headers:{'content-type':'application/json',apikey:publicKey,authorization:`Bearer ${token}`,...headers},
    body:JSON.stringify(body)
  });
}

for(const bundleId of ['im.seex.sao2','com.kiko.travelcommunity']) for(const variant of ['a','b']) test(`authenticated live ${bundleId} account receives server group ${variant}`,async()=>{
  const f=fixture({variant}); const response=await f.handler(request({bundleId}));
  assert.equal(response.status,200); assert.deepEqual(await response.json(),{environment:'qa',variant});
  assert.equal(response.headers.get('cache-control'),'no-store');
  assert.equal(f.calls.length,2);
  assert.deepEqual(JSON.parse(f.calls[1].body),{p_user_id:userID,p_session_id:sessionID,p_bundle_id:bundleId});
  assert.equal(f.calls[1].headers.authorization,`Bearer ${secretKey}`);
});

test('client cannot supply a user or override its own group',async()=>{
  const f=fixture(); const r=await f.handler(request({bundleId:'im.seex.sao2',userId:userID,variant:'a'}));
  assert.equal(r.status,400); assert.equal(f.calls.length,0);
});
test('unit-test and unknown bundles do not enter routing',async()=>{
  for(const bundleId of ['im.seex.sao2.tests','com.kiko.travelcommunity.tests','com.example.other','com.kiko.travelcommunity.extra']) {
    const f=fixture(); assert.equal((await f.handler(request({bundleId}))).status,400);
    assert.equal(f.calls.length,0);
  }
});
test('invalid API key never reaches Auth or routing',async()=>{
  const f=fixture(); assert.equal((await f.handler(request(undefined,{apikey:'wrong'}))).status,401);
  assert.equal(f.calls.length,0);
});
test('expired token is rejected',async()=>{
  const f=fixture(); const expired=jwt({sub:userID,session_id:sessionID,role:'authenticated',exp:now-1});
  assert.equal((await f.handler(request(undefined,{authorization:`Bearer ${expired}`}))).status,401);
  assert.equal(f.calls.length,0);
});
test('Auth verification failure never falls back to B',async()=>{
  const f=fixture({authStatus:401,authUser:{message:'invalid'}}); const r=await f.handler(request());
  assert.equal(r.status,401); assert.equal(f.calls.length,1); assert.equal((await r.json()).variant,undefined);
});
test('verified user must match token identity',async()=>{
  const f=fixture({authUser:{id:'10000000-0000-4000-8000-000000000002'}});
  assert.equal((await f.handler(request())).status,401); assert.equal(f.calls.length,1);
});
test('signed-out or stale database session is rejected',async()=>{
  const f=fixture({rpcStatus:400,rpcBody:{message:'invalid_session'}});const r=await f.handler(request());
  assert.equal(r.status,401);assert.equal((await r.json()).variant,undefined);
});
test('unknown or unavailable backend response never routes to B',async()=>{
  for(const config of [{rpcStatus:503},{throws:true},{rpcBody:{environment:'qa',variant:'c'}},{rpcBody:{environment:'production',variant:'b'}}]){
    const f=fixture(config);const r=await f.handler(request());assert.equal(r.status,503);assert.equal((await r.json()).variant,undefined);
  }
});
test('GET and oversized bodies are rejected before upstream calls',async()=>{
  const f=fixture();assert.equal((await f.handler(new Request('https://project.example.test'))).status,405);
  assert.equal((await f.handler(request({bundleId:'im.seex.sao2',extra:'x'.repeat(5000)}))).status,400);
  assert.equal(f.calls.length,0);
});
