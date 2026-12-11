import test from 'node:test';
import assert from 'node:assert/strict';

// The missing implementation reports 501 during RED, so failures name the missing behavior.
async function handlerModule(path) {
  try { return await import(path); }
  catch (error) {
    if (error.code !== 'ERR_MODULE_NOT_FOUND') throw error;
    return {createHandler: () => async () => Response.json({code:'not_implemented'},{status:501})};
  }
}
const {createHandler:createStart} = await handlerModule('../functions/local-entry-start/core.mjs');
const {createHandler:createConfirm} = await handlerModule('../functions/local-entry-confirm/core.mjs');
const userID='10000000-0000-4000-8000-000000000001';
const sessionID='20000000-0000-4000-8000-000000000001';
const deviceNo='30000000-0000-4000-8000-000000000001';
const registrationId='40000000-0000-4000-8000-000000000001';
const leaseId='50000000-0000-4000-8000-000000000001';
const now=1796864400;
const jwt = claims => `e30.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.signature`;
const publicKey=jwt({role:'anon'}), secretKey=jwt({role:'service_role'});
const token=jwt({sub:userID,session_id:sessionID,role:'authenticated',exp:now+600});
const startBody={bundleId:'im.seex.sao2',appVersion:'1.0',deviceNo};
const orderBody={...startBody,orderCode:' order-one ',productId:'com.example.sku',transactionId:'9000000000000001',payload:'cmVjZWlwdC1h',environment:'Sandbox'};
const rawStartup=' {"code":0,"data":{"jjgktc1ku":" channel ","scgbca9e70":"wss://socket.example.test/p?x=y","vsawn76f":"https://support.example.test/"},"other":{"enabled":true,"large":1234567890123456789}} ';
const nativeCommunityMarker='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community';
const expectedEnvelope={lg3m7f8d:'1.0',g51usk3ix9:deviceNo,fnpwczue:'9000000000000001',jopqqh4z:'cmVjZWlwdC1h',z3xe7ik0y0:' order-one '};

function fixture({variant='b',authStatus=200,authUser={id:userID,email:'private@example.test'},routeStatus=200,routeBody,
  acceptStatus=200,acceptBody={accepted:true,registrationId,deliveryStatus:'pending',duplicate:false},
  upstreamStatus=200,upstreamText=rawStartup,upstreamThrows=false,claimStatus=200,claimBody,
  beginStatus=200,beginBody={send:true},completeStatus=200,modern=false,badModern=false,rpcOverrides={}}={}) {
  const calls=[];
  const env=key=>({SUPABASE_URL:'https://project.example.test',SUPABASE_ANON_KEY:publicKey,SUPABASE_SERVICE_ROLE_KEY:secretKey,
    ...(modern?{SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}:{}),
    ...(badModern?{SUPABASE_SECRET_KEYS:'{"default":"bad"}'}:{})})[key];
  const fetcher=async(url,options)=>{
    const entry={url:String(url),...options};calls.push(entry);
    const path=new URL(url).pathname;
    if(new URL(url).host==='kiko.kikoyhxy.top') {
      if(upstreamThrows)throw new Error('connection result unknown');
      return new Response(upstreamText,{status:upstreamStatus,headers:{'content-type':'application/json'}});
    }
    assert.equal(new URL(url).origin,'https://project.example.test');
    const rpcName=path.startsWith('/rest/v1/rpc/')?path.slice('/rest/v1/rpc/'.length):null;
    if(rpcName&&Object.hasOwn(rpcOverrides,rpcName))return await rpcOverrides[rpcName](entry);
    if(path==='/auth/v1/user')return Response.json(authUser,{status:authStatus});
    if(path.endsWith('/qa_entry_route'))return Response.json(routeBody??{environment:'qa',variant},{status:routeStatus});
    if(path.endsWith('/local_b_relay_accept'))return Response.json(acceptBody,{status:acceptStatus});
    if(path.endsWith('/local_b_relay_claim'))return Response.json(claimBody??{items:[{registrationId,leaseId,upstream:expectedEnvelope}]},{status:claimStatus});
    if(path.endsWith('/local_b_relay_begin'))return Response.json(beginBody,{status:beginStatus});
    if(path.endsWith('/local_b_relay_complete'))return Response.json({recorded:true},{status:completeStatus});
    throw new Error(`Unexpected dependency ${path}`);
  };
  return {calls,start:createStart({env,fetcher,now:()=>now}),confirm:createConfirm({env,fetcher,now:()=>now})};
}
function request(kind,body=kind==='start'?startBody:orderBody,headers={}) {
  return new Request(`https://project.example.test/functions/v1/local-entry-${kind}`,{method:'POST',
    headers:{'content-type':'application/json',apikey:publicKey,authorization:`Bearer ${token}`,...headers},body:JSON.stringify(body)});
}
const dispatch=body=>new Request('https://project.example.test/functions/v1/local-entry-confirm/dispatch',{
  method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body??{wakeToken:'a'.repeat(64)})});
const upstreamCalls=f=>f.calls.filter(c=>c.url.startsWith('https://kiko.kikoyhxy.top/'));
const completeCalls=f=>f.calls.filter(c=>c.url.endsWith('/local_b_relay_complete')).map(c=>JSON.parse(c.body));

test('start preserves the entire raw success object and sends only the three frozen fields',async()=>{
  const f=fixture();const r=await f.start(request('start',undefined,{'X-Real-IP':'8.8.8.8','X-Forwarded-For':'1.1.1.1',pushToken:'must-not-leak'}));
  assert.equal(r.status,200);assert.equal(await r.text(),rawStartup);assert.equal(r.headers.get('cache-control'),'no-store');
  const [upstream]=upstreamCalls(f);assert.equal(upstream.url,'https://kiko.kikoyhxy.top/v4/gj2ao57p/qjal7lga0');
  assert.equal(upstream.method,'POST');assert.equal(upstream.redirect,'error');
  assert.deepEqual(JSON.parse(upstream.body),{lg3m7f8d:'1.0',g51usk3ix9:deviceNo,mt57f5gx:2});
  assert.deepEqual(upstream.headers,{'content-type':'application/json',accept:'application/json'});
  assert.equal(f.calls[0].url,'https://project.example.test/auth/v1/user');
  assert.deepEqual(JSON.parse(f.calls[1].body),{p_user_id:userID,p_session_id:sessionID,p_bundle_id:'im.seex.sao2'});
});

for(const kind of ['start','confirm']) {
  test(`${kind} keeps A accounts out of every private upstream operation`,async()=>{
    const f=fixture({variant:'a'});const r=await f[kind](request(kind));
    assert.equal(r.status,kind==='start'?200:403);assert.equal(f.calls.length,2);assert.equal(upstreamCalls(f).length,0);
    if(kind==='start')assert.deepEqual(await r.json(),{code:0,data:{vsawn76f:nativeCommunityMarker}});
  });
  test(`${kind} validates the configured API key before Auth`,async()=>{
    const f=fixture();assert.equal((await f[kind](request(kind,undefined,{apikey:'bad'}))).status,401);assert.equal(f.calls.length,0);
  });
  test(`${kind} fails closed when modern secret configuration is malformed`,async()=>{
    const f=fixture({badModern:true});assert.equal((await f[kind](request(kind))).status,503);assert.equal(f.calls.length,0);
  });
  test(`${kind} accepts modern keys and the existing public legacy key`,async()=>{
    for(const key of ['sb_publishable_test',publicKey]) {
      const f=fixture({modern:true});assert.ok((await f[kind](request(kind,undefined,{apikey:key}))).ok);
      const rpc=f.calls.find(c=>c.url.endsWith('/qa_entry_route'));assert.equal(rpc.headers.authorization,'Bearer sb_secret_test');
    }
  });
  test(`${kind} rejects forged, expired, anonymous or identity-mismatched sessions`,async()=>{
    for(const options of [
      {authStatus:401,authUser:{message:'bad signature'}},
      {authUser:{id:'10000000-0000-4000-8000-000000000002'}},
      {authUser:{id:userID,is_anonymous:true}},
      {routeStatus:400,routeBody:{message:'invalid_session'}},
    ]) {
      const f=fixture(options);assert.equal((await f[kind](request(kind))).status,401);assert.equal(upstreamCalls(f).length,0);
    }
    const f=fixture();const expired=jwt({sub:userID,session_id:sessionID,role:'authenticated',exp:now-1});
    assert.equal((await f[kind](request(kind,undefined,{authorization:`Bearer ${expired}`}))).status,401);assert.equal(f.calls.length,0);
  });
  test(`${kind} does not authorize from user_metadata or unknown routing results`,async()=>{
    for(const routeBody of [{environment:'qa',variant:'c'},{environment:'production',variant:'b'}]) {
      const f=fixture({routeBody,authUser:{id:userID,user_metadata:{variant:'b'}}});
      assert.equal((await f[kind](request(kind))).status,503);assert.equal(upstreamCalls(f).length,0);
    }
  });
  test(`${kind} rejects non-POST methods and unsupported paths`,async()=>{
    const f=fixture();assert.equal((await f[kind](new Request('https://project.example.test'))).status,405);
    const req=request(kind);const other=new Request(`${req.url}/other`,req);assert.equal((await f[kind](other)).status,404);
    assert.equal(f.calls.length,0);
  });
  test(`${kind} rejects additional fields, unknown/test bundles and invalid installation UUIDs`,async()=>{
    const base=kind==='start'?startBody:orderBody;
    for(const body of [{...base,pushToken:'not-allowed'},{...base,userId:userID},{...base,bundleId:'com.kiko.travelcommunity.tests'},{...base,bundleId:'im.seex.sao2.tests'},{...base,bundleId:'com.example.other'},
      {...base,deviceNo:'not-a-uuid'},{...base,appVersion:''},{...base,appVersion:1},[],null]) {
      const f=fixture();assert.equal((await f[kind](request(kind,body))).status,400);assert.equal(f.calls.length,0);
    }
  });
}

for(const bundleId of ['im.seex.sao2','com.kiko.travelcommunity']) {
  test(`one startup call resolves a live A session without contacting B for ${bundleId}`,async()=>{
    const f=fixture({variant:'a'});
    const response=await f.start(request('start',{...startBody,bundleId}));
    assert.equal(response.status,200);
    assert.deepEqual(await response.json(),{code:0,data:{vsawn76f:nativeCommunityMarker}});
    assert.equal(response.headers.get('cache-control'),'no-store');
    assert.equal(f.calls.filter(c=>c.url.endsWith('/auth/v1/user')).length,1);
    assert.equal(f.calls.filter(c=>c.url.endsWith('/qa_entry_route')).length,1);
    assert.equal(upstreamCalls(f).length,0);
    assert.equal(f.calls.filter(c=>c.url.endsWith('/local_b_relay_accept')).length,0);
  });
}

for(const bundleId of ['im.seex.sao2','com.kiko.travelcommunity']) for(const kind of ['start','confirm']) {
  test(`${kind} accepts ${bundleId} and preserves its bundle in authorization and registration`,async()=>{
    const f=fixture(); const body={...(kind==='start'?startBody:orderBody),bundleId};
    const r=await f[kind](request(kind,body)); assert.ok(r.ok);
    const route=JSON.parse(f.calls.find(c=>c.url.endsWith('/qa_entry_route')).body);
    assert.equal(route.p_bundle_id,bundleId);
    if(kind==='confirm') {
      const accept=JSON.parse(f.calls.find(c=>c.url.endsWith('/local_b_relay_accept')).body);
      assert.equal(accept.p_bundle_id,bundleId);
    }
  });
}

test('start allows missing optional support without altering the rest of the object',async()=>{
  const raw='{"code":0,"data":{"jjgktc1ku":"room","scgbca9e70":"wss://socket.example.test"},"extra":[1,2]}';
  const f=fixture({upstreamText:raw});const r=await f.start(request('start'));assert.equal(r.status,200);assert.equal(await r.text(),raw);
});
for(const bundleId of ['im.seex.sao2','com.kiko.travelcommunity']) {
  test(`start preserves the exact native community marker without socket fields for ${bundleId}`,async()=>{
    const raw=` {"code":0,"data":{"vsawn76f":"${nativeCommunityMarker}"},"extra":{"large":1234567890123456789}} `;
    const f=fixture({upstreamText:raw});const r=await f.start(request('start',{...startBody,bundleId}));
    assert.equal(r.status,200);assert.equal(await r.text(),raw);
    assert.equal(r.headers.get('cache-control'),'no-store');assert.equal(upstreamCalls(f).length,1);
    assert.deepEqual(JSON.parse(f.calls.find(c=>c.url.endsWith('/qa_entry_route')).body),{p_user_id:userID,p_session_id:sessionID,p_bundle_id:bundleId});
  });
}
test('start does not treat near-marker URLs or wrong marker types as native routing',async()=>{
  for(const marker of [null,false,0,{},[],nativeCommunityMarker+'/',nativeCommunityMarker+'?extra=1',
    ' '+nativeCommunityMarker,nativeCommunityMarker+' ',nativeCommunityMarker.replace('https:','http:'),
    nativeCommunityMarker.replace('dmbxaalmrqnypjprlwbx.supabase.co','other.supabase.co'),
    nativeCommunityMarker.replace('#kiko-native-community','#kiko-native-community-extra')]) {
    const f=fixture({upstreamText:JSON.stringify({code:0,data:{vsawn76f:marker}})});
    const r=await f.start(request('start'));assert.equal(r.status,502,JSON.stringify(marker));
    const body=await r.json();assert.equal(body.variant,undefined);assert.equal(body.data,undefined);
    assert.equal(upstreamCalls(f).length,1);
  }
});
test('start refuses an exact native marker when the response status, code or data is invalid',async()=>{
  for(const options of [
    {upstreamStatus:503,upstreamText:JSON.stringify({code:0,data:{vsawn76f:nativeCommunityMarker}})},
    {upstreamText:JSON.stringify({code:1,data:{vsawn76f:nativeCommunityMarker}})},
    {upstreamText:JSON.stringify({code:'0',data:{vsawn76f:nativeCommunityMarker}})},
    {upstreamText:JSON.stringify({code:false,data:{vsawn76f:nativeCommunityMarker}})},
    {upstreamText:JSON.stringify({code:0,data:[{vsawn76f:nativeCommunityMarker}]})},
    {upstreamText:JSON.stringify({code:0,data:null,vsawn76f:nativeCommunityMarker})},
    {upstreamThrows:true},
  ]) {
    const f=fixture(options);const r=await f.start(request('start'));assert.equal(r.status,502);
    const body=await r.json();assert.equal(body.variant,undefined);assert.equal(body.data,undefined);
    assert.equal(upstreamCalls(f).length,1);
  }
});
test('start preserves optional support values verbatim even when the client cannot adopt them as HTTPS',async()=>{
  for(const optional of ['null','""','"http://support.example.test"','"not-a-url"','42','false','{"unexpected":true}','["value"]']) {
    const raw=` {"code":0,"data":{"jjgktc1ku":"room","scgbca9e70":"wss://socket.example.test","vsawn76f":${optional}},"extra":{"large":1234567890123456789}} `;
    const f=fixture({upstreamText:raw});const r=await f.start(request('start'));
    assert.equal(r.status,200,`optional support ${optional}`);assert.equal(await r.text(),raw);
  }
});
test('start returns upstream failures without fallback or a second attempt',async()=>{
  for(const options of [{upstreamStatus:403,upstreamText:'CDN restricted'},{upstreamThrows:true},{upstreamText:'{"code":7,"data":{}}'}]) {
    const f=fixture(options);const r=await f.start(request('start'));assert.equal(r.status,502);assert.equal(upstreamCalls(f).length,1);
    const body=await r.json();assert.equal(body.variant,undefined);assert.equal(body.data,undefined);
  }
});
test('start rejects malformed successful config rather than publishing incomplete socket state',async()=>{
  const data={jjgktc1ku:'room',scgbca9e70:'wss://socket.example.test'};
  for(const raw of ['[]','null','not JSON',JSON.stringify({code:'0',data}),JSON.stringify({code:0,data:{...data,jjgktc1ku:' '}}),
    JSON.stringify({code:0,data:{...data,scgbca9e70:'ws://socket.example.test'}}),
    JSON.stringify({code:0,data:{...data,scgbca9e70:'wss://user:pass@socket.example.test'}})]) {
    const f=fixture({upstreamText:raw});assert.equal((await f.start(request('start'))).status,502);
  }
});

test('confirm acknowledges only the persisted binding and never sends to upstream in the client request',async()=>{
  const f=fixture();const r=await f.confirm(request('confirm'));assert.equal(r.status,202);
  assert.deepEqual(await r.json(),{accepted:true,registrationId,deliveryStatus:'pending'});
  assert.equal(upstreamCalls(f).length,0);const accept=f.calls.find(c=>c.url.endsWith('/local_b_relay_accept'));
  assert.deepEqual(JSON.parse(accept.body),{p_user_id:userID,p_session_id:sessionID,p_bundle_id:'im.seex.sao2',p_app_version:'1.0',p_device_no:deviceNo,
    p_order_code:' order-one ',p_product_id:'com.example.sku',p_transaction_id:'9000000000000001',p_payload:'cmVjZWlwdC1h',p_environment:'Sandbox'});
});
for(const [field,value] of [['orderCode','\n\t order-one \t\n'],['productId','\tcom.example.sku\n']]) {
  test(`confirm preserves a nonblank original ${field} containing surrounding newline or tab`,async()=>{
    const body={...orderBody,[field]:value};const f=fixture();
    assert.equal((await f.confirm(request('confirm',body))).status,202);
    const accept=JSON.parse(f.calls.find(call=>call.url.endsWith('/local_b_relay_accept')).body);
    assert.equal(accept.p_order_code,body.orderCode);assert.equal(accept.p_product_id,body.productId);
    assert.equal(upstreamCalls(f).length,0);
  });
}
test('a persisted repeat stays 2xx even when delivery requires reconciliation',async()=>{
  for(const deliveryStatus of ['pending','reserved','sending','confirmed','rejected','unknown','retry_exhausted']) {
    const f=fixture({acceptBody:{accepted:true,registrationId,deliveryStatus,duplicate:true}});const r=await f.confirm(request('confirm'));
    assert.equal(r.status,200);assert.deepEqual(await r.json(),{accepted:true,registrationId,deliveryStatus});assert.equal(upstreamCalls(f).length,0);
  }
});
test('confirm never acknowledges failed persistence, conflicting ownership or stale authorization',async()=>{
  for(const [options,status] of [[{acceptStatus:500,acceptBody:{message:'db unavailable'}},503],
    [{acceptStatus:409,acceptBody:{message:'binding_conflict'}},409],
    [{acceptStatus:400,acceptBody:{message:'invalid_session'}},401],
    [{acceptStatus:400,acceptBody:{message:'entry_not_allowed'}},403],
    [{acceptBody:{accepted:true}},503]]) {
    const f=fixture(options);assert.equal((await f.confirm(request('confirm'))).status,status);assert.equal(upstreamCalls(f).length,0);
  }
});
test('confirm preserves exact Sandbox or Production and refuses incomplete payment envelopes',async()=>{
  const f=fixture();assert.equal((await f.confirm(request('confirm',{...orderBody,environment:'Production'}))).status,202);
  for(const change of [{environment:'sandbox'},{environment:'Xcode'},{orderCode:' '},{orderCode:'\n\t '},{productId:''},{productId:'\t\r\n'},{transactionId:'1x'},{payload:''},{payload:'not-base64!'},
    {appVersion:'x'.repeat(65)},{transactionId:9000000000000001}]) {
    const f=fixture();assert.equal((await f.confirm(request('confirm',{...orderBody,...change}))).status,400);assert.equal(f.calls.length,0);
  }
});
test('request limits reject a huge body and malformed content types before Auth',async()=>{
  for(const kind of ['start','confirm']) {
    const f=fixture();const base=kind==='start'?startBody:orderBody;
    assert.equal((await f[kind](request(kind,{...base,payload:'a'.repeat(4*1024*1024)}))).status,400);
    assert.equal((await f[kind](request(kind,base,{'content-type':'text/plain'}))).status,400);assert.equal(f.calls.length,0);
  }
});
test('confirm handles a valid Base64 receipt at the declared maximum without a validation stack overflow',async()=>{
  const f=fixture();const receipt=Buffer.alloc(2100000,97).toString('base64');
  assert.equal((await f.confirm(request('confirm',{...orderBody,payload:receipt}))).status,202);
});

test('dispatch requires its one-time capability and rejects client-envelope or malformed bodies',async()=>{
  for(const body of [{},orderBody,{wakeToken:'short'},{wakeToken:'a'.repeat(64),payload:'secret'}]) {
    const f=fixture();assert.equal((await f.confirm(dispatch(body))).status,400);assert.equal(f.calls.length,0);
  }
  const f=fixture({claimStatus:403,claimBody:{message:'invalid_dispatch'}});assert.equal((await f.confirm(dispatch())).status,403);
  assert.equal(upstreamCalls(f).length,0);
});
test('dispatch freezes the sent envelope and durably starts the attempt before sending',async()=>{
  const f=fixture({upstreamText:'{"code":0,"message":"pay success"}'});const r=await f.confirm(dispatch());assert.equal(r.status,200);
  const [upstream]=upstreamCalls(f);assert.equal(upstream.url,'https://kiko.kikoyhxy.top/v4/o2rg58vy');
  assert.equal(upstream.method,'POST');assert.equal(upstream.redirect,'error');assert.deepEqual(JSON.parse(upstream.body),expectedEnvelope);
  assert.deepEqual(upstream.headers,{'content-type':'application/json',accept:'application/json'});
  assert.ok(f.calls.findIndex(c=>c.url.endsWith('/local_b_relay_begin'))<f.calls.indexOf(upstream));
  assert.deepEqual(completeCalls(f),[{p_registration_id:registrationId,p_lease_id:leaseId,p_outcome:'confirmed',p_http_status:200,p_business_code:0}]);
  const text=await r.text();assert.equal(text.includes(orderBody.payload),false);assert.equal(text.includes(orderBody.orderCode),false);
});
test('dispatch never sends when the durable attempt cannot start or the lease was reclaimed',async()=>{
  for(const options of [{beginStatus:500},{beginBody:{send:false}}]) {
    const f=fixture(options);await f.confirm(dispatch());assert.equal(upstreamCalls(f).length,0);
  }
});
test('dispatch records ambiguous outcomes once without any automatic upstream retry',async()=>{
  for(const options of [{upstreamThrows:true},{upstreamStatus:503,upstreamText:'unavailable'},
    {upstreamText:'HTML instead of result'},{upstreamText:'{}'},{upstreamText:'{"code":"0"}'}]) {
    const f=fixture(options);assert.equal((await f.confirm(dispatch())).status,200);
    assert.equal(upstreamCalls(f).length,1);assert.equal(completeCalls(f).length,1);assert.equal(completeCalls(f)[0].p_outcome,'unknown');
  }
});
test('dispatch records a conclusive upstream business rejection without treating it as credit',async()=>{
  const f=fixture({upstreamText:'{"code":23,"message":"rejected"}'});assert.equal((await f.confirm(dispatch())).status,200);
  assert.equal(completeCalls(f)[0].p_outcome,'rejected');assert.equal(completeCalls(f)[0].p_business_code,23);
});
test('failed result persistence fails dispatch and never repeats the upstream send',async()=>{
  const f=fixture({completeStatus:500,upstreamText:'{"code":0}'});assert.equal((await f.confirm(dispatch())).status,503);
  assert.equal(upstreamCalls(f).length,1);
});

test('recreated handlers recover the same registration after its database response is lost',async()=>{
  let binding=null,registrations=0,acceptCalls=0;
  const rpcOverrides={local_b_relay_accept:async entry=>{
    const submitted=JSON.parse(entry.body);acceptCalls++;
    if(binding===null){binding=submitted;registrations++;throw new TypeError('committed registration response was lost');}
    assert.deepEqual(submitted,binding,'recovery must preserve the original owner and frozen envelope');
    return Response.json({accepted:true,registrationId,deliveryStatus:'pending',duplicate:true});
  }};
  const initial=fixture({rpcOverrides});assert.equal((await initial.confirm(request('confirm'))).status,503);
  for(let recovery=0;recovery<5;recovery++){
    const restarted=fixture({rpcOverrides});const response=await restarted.confirm(request('confirm'));
    assert.equal(response.status,200);assert.deepEqual(await response.json(),{accepted:true,registrationId,deliveryStatus:'pending'});
    assert.equal(upstreamCalls(restarted).length,0);
  }
  assert.equal(registrations,1);assert.equal(acceptCalls,6);assert.equal(upstreamCalls(initial).length,0);
});

for(const [name,upstreamThrows,completeStatus,expectedStatus] of [
  ['upstream success response is lost',true,200,200],
  ['successful upstream result cannot be persisted',false,500,503],
]){
  test(`recreated dispatch cannot send again after ${name}`,async()=>{
    let started=false;
    const rpcOverrides={local_b_relay_begin:async()=>{
      const send=!started;started=true;return Response.json({send});
    }};
    const original=fixture({rpcOverrides,upstreamThrows,completeStatus,upstreamText:'{"code":0}'});
    assert.equal((await original.confirm(dispatch())).status,expectedStatus);
    assert.equal(upstreamCalls(original).length,1);assert.equal(completeCalls(original).length,1);
    assert.equal(completeCalls(original)[0].p_outcome,upstreamThrows?'unknown':'confirmed');
    for(let recovery=0;recovery<5;recovery++){
      // Even if a delayed/repeated claim contains the same old lease, the durable begin gates sending.
      const restarted=fixture({rpcOverrides,upstreamText:'{"code":0}'});
      assert.equal((await restarted.confirm(dispatch())).status,200);
      assert.equal(upstreamCalls(restarted).length,0);assert.equal(completeCalls(restarted).length,0);
    }
  });
}
