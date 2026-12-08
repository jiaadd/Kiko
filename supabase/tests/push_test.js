// UNEXECUTED. Deno test source: real cores, injected transport/provider, no network.
import {createHandler,createDetachHandler} from '../functions/push/core.js';
import {createWorker} from '../functions/push/worker.js';
import {createProvider,notificationPayload,classifyResult} from '../functions/push/provider.js';
const A='11111111-1111-4111-8111-111111111111', S='22222222-2222-4222-8222-222222222222', E='33333333-3333-4333-8333-333333333333', B='44444444-4444-4444-8444-444444444444', L='55555555-5555-4555-8555-555555555555';
const assert=(v,m='assertion failed')=>{if(!v)throw new Error(m);};
const key='sb_publishable_test_placeholder_only';
const jwt=`x.${btoa(JSON.stringify({sub:A,session_id:S,role:'authenticated',exp:9999999999}))}.x`;
const env=n=>({SUPABASE_URL:'https://example.invalid',SUPABASE_ANON_KEY:key,SUPABASE_SERVICE_ROLE_KEY:'sb_secret_test_placeholder_only'}[n]);
const req=body=>new Request('https://example.invalid',{method:'POST',headers:{apikey:key,authorization:`Bearer ${jwt}`,'content-type':'application/json'},body:JSON.stringify(body)});
Deno.test('testAuthBeforeBodyAndNoOwnerSelection',async()=>{
 let bodyReads=0,calls=[];const request=req({action:'status',environment:'sandbox'});Object.defineProperty(request,'body',{get(){bodyReads++;throw new Error('must not parse');}});
 // Auth's non-success response is JSON, matching the upstream transport contract.
 let h=createHandler({env,fetcher:async()=>{calls.push('auth');return Response.json({message:'Unauthorized'},{status:401});}});
 assert((await h(request)).status===401);assert(bodyReads===0&&calls.length===1);
 h=createHandler({env,fetcher:async(url,init)=>{calls.push(String(url));if(String(url).endsWith('/user'))return Response.json({id:A});const p=JSON.parse(init.body);assert(p.p_user_id===A&&p.p_session_id===S);return Response.json({configured:false,registered:false});}});
 assert((await h(req({action:'status',environment:'sandbox',owner_id:A}))).status===400);
});
Deno.test('testBindingRetryCannotResurrect',async()=>{
 let register=0;const h=createHandler({env,providerReady:()=>true,fetcher:async(url,init)=>{if(String(url).endsWith('/user'))return Response.json({id:A});const p=JSON.parse(init.body);if(p.p_action==='status')return Response.json({configured:true,registered:false});register++;return Response.json({message:'registration_conflict'},{status:409});}});
 const r=await h(req({action:'register',request_id:E,challenge_id:B,token:'ab',environment:'sandbox',detach_token:'a'.repeat(64)}));assert(r.status===409&&register===1);assert(!(await r.text()).includes('token'));
});
function workerHarness({manifest=true,result={outcome:'accepted'},clock=()=>0}={}){
 const calls=[];let sends=0,claims=0;const rpc=async(name,p)=>{calls.push([name,p]);if(name==='push_claim'){claims++;if(claims>1)throw Object.assign(new Error(),{code:'invalid_wake'});return {batch_id:B,lease_token:L,delivery_ids:[A,S]};}if(p.p_action==='manifest')return manifest?{delivery_id:p.p_payload.delivery_id,event_id:E,version:B,token:'ab',environment:'sandbox',expires_at:new Date(300000).toISOString()}:null;return {recorded:true};};
 const worker=createWorker({rpc,now:clock,providerFactory:()=>({ready:true,send:async()=>{sends++;return result;},close(){}})});
 return {worker,calls,sends:()=>sends};
}
Deno.test('testWorkerReplayAndPartialCascadeAnchor',async()=>{
 const h=workerHarness();const r=()=>new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'a'.repeat(64)})});assert((await h.worker(r())).status===200);assert(h.sends()===2);assert(h.calls.filter(x=>x[1].p_action==='finish').length===1);assert((await h.worker(r())).status===403);assert(h.sends()===2);
});
Deno.test('testUnreadAndPendingSourceSuppression',async()=>{
 const h=workerHarness({manifest:false});const r=await h.worker(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'a'.repeat(64)})}));assert(r.status===200&&h.sends()===0);assert(h.calls.filter(x=>x[1].p_action==='manifest').length===2);
});
Deno.test('testProviderPayloadAndDeadline',async()=>{
 const p=notificationPayload(E);assert(JSON.stringify(Object.keys(p).sort())===JSON.stringify(['aps','event_id']));assert(p.aps.alert.body==='You have a new notification.'&&!('badge' in p.aps));
 let clients=0,fetches=0;const provider=createProvider({env:()=>undefined,now:()=>0,clientFactory:()=>{clients++;throw new Error();},fetcher:async()=>{fetches++;throw new Error();}});assert(!provider.ready);assert((await provider.send({event_id:E,token:'ab',environment:'sandbox',expires_at:new Date(300000).toISOString()},-1)).outcome==='retry');assert(clients===0&&fetches===0);
 assert(classifyResult(429,{}).outcome==='retry');assert(classifyResult(500,{}).outcome==='retry');
});
Deno.test('testProvider410VersionAndTimestamp',()=>{
 assert(classifyResult(410,{reason:'Unregistered',timestamp:1700000000000}).invalidated_at===1700000000000);
 assert(classifyResult(410,{reason:'Unregistered'}).outcome==='permanent');assert(classifyResult(400,{reason:'BadDeviceToken'}).outcome==='invalid_token');assert(classifyResult(403,{reason:'InvalidProviderToken'}).outcome==='permanent');
});

Deno.test('testProviderPositivePayloadUsesFixedHostAndOriginalDeadline',async()=>{
 const seen=[];let options,closed=0;
 const env=n=>({APNS_TEAM_ID:'ABCDEFGHIJ',APNS_KEY_ID:'KLMNOPQRST',APNS_PRIVATE_KEY:'-----BEGIN PRIVATE KEY-----\n'+'A'.repeat(80)+'\n-----END PRIVATE KEY-----'}[n]);
 const p=createProvider({env,http2Supported:true,now:()=>1000,signAuthorization:async()=>'test-only-placeholder',clientFactory:o=>{options=o;return {close(){closed++;}};},fetcher:async(url,init)=>{seen.push([url,init]);return new Response(null,{status:200});}});
 assert(p.ready);const r=await p.send({event_id:E,token:'abcdef',environment:'sandbox',expires_at:new Date(300000).toISOString()},50000);
 assert(r.outcome==='accepted'&&seen.length===1);assert(seen[0][0]==='https://api.sandbox.push.apple.com/3/device/abcdef');
 assert(options.http1===false&&options.http2===true);const i=seen[0][1];assert(i.headers['apns-topic']==='com.kiko.travelcommunity'&&i.headers['apns-expiration']==='300');assert(i.headers['apns-collapse-id']===E&&i.redirect==='error');assert(JSON.stringify(JSON.parse(i.body))===JSON.stringify(notificationPayload(E)));p.close();assert(closed===1);
});
Deno.test('testColdDeniedPermissionUsesExactStatusVersionWithoutProvider',async()=>{
 const seen=[];const h=createHandler({env,providerReady:()=>false,fetcher:async(url,init)=>{if(String(url).endsWith('/user'))return Response.json({id:A});const p=JSON.parse(init.body);seen.push(p);return Response.json(p.p_action==='status'?{configured:false,registered:true,registration_id:B}:{unregistered:true});}});
 const s=await (await h(req({action:'status',environment:'sandbox'}))).json();assert(!s.configured&&s.registration_id===B);
 assert((await h(req({action:'unregister',registration_id:B}))).status===200);
 assert(seen.at(-1).p_payload.registration_id===B&&seen.at(-1).p_user_id===A&&seen.at(-1).p_session_id===S);
});
Deno.test('testDetachIsCapabilityOnlyAndHasNoUnknownOracle',async()=>{
 let calls=0;const h=createDetachHandler({rpc:async(name,p)=>{assert(name==='push_detach'&&p.p_token==='a'.repeat(64));calls++;return {detached:true};}});
 const r=()=>new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({detach_token:'a'.repeat(64)})});
 assert((await h(r())).status===200&&(await h(r())).status===200&&calls===2);
});
Deno.test('testStatusSelectsOnlyRequestedEnvironmentAfterAuthPreflight',async()=>{
 const statuses=[];const h=createHandler({env,providerReady:()=>false,fetcher:async(url,init)=>{if(String(url).endsWith('/user'))return Response.json({id:A});const p=JSON.parse(init.body);statuses.push(p.p_payload.environment);return Response.json({configured:false,registered:p.p_payload.environment==='production',registration_id:p.p_payload.environment==='production'?B:null});}});
 assert((await h(req({action:'status'}))).status===400);
 const s=await (await h(req({action:'status',environment:'production'}))).json();assert(s.registered&&s.registration_id===B);assert(statuses.join(',')==='sandbox,sandbox,production');
});
Deno.test('testWorkerFourConcurrentMaximumAndRemainingBudget',async()=>{
 let active=0,maximum=0,release=[];const ids=Array.from({length:8},(_,i)=>`00000000-0000-4000-8000-${String(i).padStart(12,'0')}`);let claims=0;let deadlineSeen;
 const rpc=async(name,p)=>{if(name==='push_claim'){claims++;return {batch_id:B,lease_token:L,delivery_ids:ids};}if(p.p_action==='manifest')return {delivery_id:p.p_payload.delivery_id,event_id:E,version:B,token:'ab',environment:'sandbox',expires_at:new Date(300000).toISOString()};return {recorded:true};};
 const h=createWorker({rpc,now:()=>0,providerFactory:()=>({ready:true,close(){},async send(m,deadline){deadlineSeen=deadline;active++;maximum=Math.max(active,maximum);if(active===4){for(const f of release)f();release=[];}else await new Promise(r=>release.push(r));active--;return {outcome:'accepted'};}})});
 const r=await h(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'a'.repeat(64)})}));assert(r.status===200&&maximum===4&&claims===1&&deadlineSeen===49500);
});

Deno.test('testReadyProviderStallAbortsAtRemainingBudgetAndOriginalExpiry',async()=>{
 // Explicit handshakes and manually fired timers; no sleeps, event-loop yields,
 // real signing, provider calls, or elapsed wall-clock assumptions.
 const providerEnv=n=>({APNS_TEAM_ID:'ABCDEFGHIJ',APNS_KEY_ID:'KLMNOPQRST',APNS_PRIVATE_KEY:'-----BEGIN PRIVATE KEY-----\n'+'A'.repeat(80)+'\n-----END PRIVATE KEY-----'}[n]);
 for(const scenario of [
  {name:'remaining worker budget',start:1000,deadline:2500,expiry:300000,delay:1500},
  {name:'ten second call limit',start:1000,deadline:50000,expiry:300000,delay:10000},
  {name:'original expiry',start:299000,deadline:350000,expiry:300000,delay:1000},
 ]){
  let clock=scenario.start,fetches=0,clients=0,cleared=0,scheduled=0,signal,headers,timer;
  let markFetchEntered;const fetchEntered=new Promise(resolve=>{markFetchEntered=resolve;});
  const provider=createProvider({env:providerEnv,http2Supported:true,now:()=>clock,
   signAuthorization:async()=>'test-only-placeholder',
   clientFactory:options=>{clients++;assert(options.http1===false&&options.http2===true);return {close(){}};},
   scheduleTimer:(callback,delay)=>{scheduled++;timer={callback,delay,at:clock+delay};return timer;},
   cancelTimer:handle=>{assert(handle===timer);cleared++;},
   fetcher:(_url,init)=>{fetches++;signal=init.signal;headers=init.headers;markFetchEntered();return new Promise(()=>{});},
  });
  assert(provider.ready,scenario.name);
  const manifest={event_id:E,token:'abcdef',environment:'sandbox',expires_at:new Date(scenario.expiry).toISOString()};
  const pending=provider.send(manifest,scenario.deadline);
  await fetchEntered; // The real adapter reached injected I/O before timeout.
  assert(fetches===1&&clients===1&&scheduled===1&&!signal.aborted,scenario.name);
  assert(timer.delay===scenario.delay&&timer.at===Math.min(scenario.deadline,scenario.start+10000,scenario.expiry),scenario.name);
  assert(headers['apns-expiration']===String(Math.floor(scenario.expiry/1000)),scenario.name);
  clock=timer.at;timer.callback();
  const result=await pending;
  assert(result.outcome==='retry'&&signal.aborted&&cleared===1,scenario.name);
  // A further attempt with the same exhausted budget cannot start late I/O.
  // In the expiry schedule the original TTL alone is exhausted as well.
  const again=await provider.send(manifest,Math.min(scenario.deadline,timer.at));
  assert(again.outcome==='retry'&&fetches===1&&clients===1&&scheduled===1,scenario.name);
  if(scenario.name==='original expiry'){
   const expired=await provider.send(manifest,350000);
   assert(expired.outcome==='retry'&&fetches===1&&scheduled===1);
  }
  provider.close();
 }
});
