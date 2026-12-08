// SOURCE ONLY — never executed in the Module7 delivery session.
import {createHandler} from '../functions/account-deletion/core.js';
import {createWorkerHandler} from '../functions/account-deletion/worker.js';
import {createHandler as accountHandler} from '../functions/account/index.js';
function equal(a,b){if(JSON.stringify(a)!==JSON.stringify(b))throw new Error(`Expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`);}
const uid='11111111-1111-4111-8111-111111111111',sid='22222222-2222-4222-8222-222222222222',rid='33333333-3333-4333-8333-333333333333',lease='44444444-4444-4444-8444-444444444444';
const pub='sb_publishable_regression_only',secret='sb_secret_regression_only';
const env=n=>({SUPABASE_URL:'https://example.invalid',SUPABASE_ANON_KEY:pub,SUPABASE_SERVICE_ROLE_KEY:secret})[n];
const token=`e30.${btoa(JSON.stringify({sub:uid,role:'authenticated',session_id:sid,exp:4102444800})).replaceAll('=','')}.sig`;
const request=b=>new Request('https://example.invalid',{method:'POST',headers:{apikey:pub,authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify(b)});
const response=b=>new Response(JSON.stringify(b));
Deno.test('testOwnerAndBodyAllowlist',async()=>{
 const calls=[];const fetcher=async(url,init)=>{calls.push([new URL(url).pathname,init.body&&JSON.parse(init.body)]);if(String(url).endsWith('/user'))return response({id:uid,is_anonymous:false});return response({status:'none'});};
 const h=createHandler({env,fetcher});
 equal((await h(request({action:'status',owner_id:rid}))).status,400);equal(calls.length,2);
 equal((await h(request({action:'status'}))).status,200);equal(calls.at(-1)[1],{p_user_id:uid,p_session_id:sid,p_action:'status',p_payload:{}});
 const noAuth=new Request('https://example.invalid',{method:'POST',headers:{apikey:pub},body:'not-json'});const n=calls.length;equal((await h(noAuth)).status,401);equal(calls.length,n);
});
Deno.test('testNonceAndLeaseReplay',async()=>{
 let claims=0,storage=0;const h=createWorkerHandler({env,fetcher:async(url,init)=>{if(String(url).includes('account_deletion_claim')){claims++;return new Response(JSON.stringify({message:'invalid_wake'}),{status:400});}storage++;throw new Error('Unexpected irreversible call');}});
 for(let i=0;i<2;i++)equal((await h(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'a'.repeat(64)})}))).status,403);
 equal(claims,2);equal(storage,0);
});
Deno.test('testPartialStorageRetryAndAuthoritativeRecheck',async()=>{
 const actions=[],paths=[];let manifests=0;
 const h=createWorkerHandler({env,fetcher:async(url,init)=>{
  const p=new URL(url).pathname,b=JSON.parse(init.body);if(p.endsWith('claim'))return response({kind:'account',request_id:rid,lease_token:lease});
  if(p.endsWith('step')){actions.push(b.p_action);equal(b.p_request_id,rid);equal(b.p_lease_token,lease);if(b.p_action==='manifest'){manifests++;return response({objects:manifests<=2?[{bucket_id:'kiko-social',name:`${uid}/message/a.jpg`}]:[],phase:'requested'});}if(b.p_action==='purge')return response({retry:true});return response({});}
  paths.push([p,b.prefixes]);return response([]);
 }});
 equal((await h(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'a'.repeat(64)})}))).status,200);
 equal(paths,[['/storage/v1/object/kiko-social',[`${uid}/message/a.jpg`]],['/storage/v1/object/kiko-social',[`${uid}/message/a.jpg`]]]);equal(actions,['manifest','manifest','manifest','purge']);
});
Deno.test('testDeadlineLeavesLeaseForRetry',async()=>{
 let clock=0;const calls=[];const h=createWorkerHandler({env,now:()=>clock,fetcher:async(url,init)=>{const b=JSON.parse(init.body);calls.push(b.p_action??'claim');if(String(url).endsWith('claim')){clock=51000;return response({kind:'account',request_id:rid,lease_token:lease});}throw new Error('Deadline must not start work');}});
 equal((await h(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'b'.repeat(64)})}))).status,200);equal(calls,['claim']);
});
Deno.test('testLoginPendingNeverReturnsSession',async()=>{
 const calls=[];const h=accountHandler({env,fetcher:async(url,init)=>{const p=new URL(url).pathname;calls.push(p);if(p.endsWith('account_rate_limit'))return response(true);if(p.endsWith('/token'))return response({access_token:token,refresh_token:'regression',token_type:'bearer',expires_in:3600,user:{id:uid}});if(p.endsWith('account_deletion_pending')){equal(JSON.parse(init.body),{p_user_id:uid});return response(true);}if(p.endsWith('/logout')){equal(init.headers.authorization,`Bearer ${token}`);return new Response(null,{status:204});}throw new Error('Unexpected call');}});
 const r=await h(request({action:'login',email:'owner@example.invalid',password:'proof'}));equal(r.status,410);equal(await r.json(),{code:'deletion_pending',message:'Account deletion has been requested. This account is unavailable.'});equal(calls.at(-1),'/auth/v1/logout');
});
Deno.test('testInvalidLeaseNeverRemovesStorage',async()=>{
 const calls=[];const h=createWorkerHandler({env,fetcher:async(url,init)=>{
  const p=new URL(url).pathname;calls.push([p,JSON.parse(init.body)]);
  if(p.endsWith('claim'))return response({kind:'account',request_id:rid,lease_token:lease});
  if(p.endsWith('step'))return new Response(JSON.stringify({message:'invalid_lease'}),{status:400});
  throw new Error('Invalid lease must never reach Storage');
 }});
 const r=await h(new Request('https://example.invalid',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({token:'c'.repeat(64)})}));
 equal(r.status,503);equal(calls.length,3);equal(calls.map(x=>x[1].p_action??'claim'),['claim','manifest','retry']);
});
