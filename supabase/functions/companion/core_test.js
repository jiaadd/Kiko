import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHandler} from './core.js';
const uid='10000000-0000-4000-8000-000000000001',sid='20000000-0000-4000-8000-000000000001',rid='30000000-0000-4000-8000-000000000001';
const jwt=claims=>`eyJhbGciOiJIUzI1NiJ9.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.signature`;
const publicKey=jwt({role:'anon'}),secret=jwt({role:'service_role'});
const token=jwt({sub:uid,session_id:sid,role:'authenticated',exp:Math.floor(Date.now()/1000)+3600});
const env=n=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_ANON_KEY:publicKey,SUPABASE_SERVICE_ROLE_KEY:secret})[n];
const request=(body,auth=token,key=publicKey)=>new Request('https://example.test',{method:'POST',headers:{'content-type':'application/json',apikey:key,authorization:`Bearer ${auth}`},body:JSON.stringify(body)});
test('anonymous request cannot access bootstrap or trigger model work',async()=>{
 let calls=0;const h=createHandler({env,fetcher:async()=>{calls++;return Response.json({});},provider:()=>({ready:true})});
 assert.equal((await h(request({action:'bootstrap'},'bad'))).status,401);assert.equal(calls,0);
});
test('authenticated user binds SQL to server identity, not client data',async()=>{
 const calls=[];const h=createHandler({env,provider:()=>({ready:true}),fetcher:async(url,opts)=>{
  calls.push([String(url),opts]);
  if(String(url).endsWith('/auth/v1/user'))return Response.json({id:uid,is_anonymous:false});
  return Response.json({settings:{role_id:null},roles:[],wallet:{available:475,reserved:0,refund_debt:0}});
 }});
 const response=await h(request({action:'bootstrap'}));assert.equal(response.status,200);
 const rpc=JSON.parse(calls[1][1].body);assert.equal(rpc.p_user_id,uid);assert.equal(rpc.p_session_id,sid);
 assert.equal(response.headers.get('cache-control'),'no-store');
});
test('auth failures and unknown fields never reach paid RPC',async()=>{
 let rpcs=0;const h=createHandler({env,provider:()=>({ready:true}),fetcher:async(url)=>{
  if(String(url).includes('/auth/'))return Response.json({id:uid,is_anonymous:false});rpcs++;return Response.json({});
 }});
 assert.equal((await h(request({action:'submit',request_id:rid,conversation_id:rid,question:'Hello',price:0}))).status,400);
 assert.equal(rpcs,0);
});
test('provider failure is fenced and server release determines wallet result',async()=>{
 let finished;const h=createHandler({env,provider:()=>({ready:true,generate:async()=>{throw Error('no result');}}),fetcher:async(url,opts)=>{
  if(String(url).includes('/auth/'))return Response.json({id:uid,is_anonymous:false});
  const b=JSON.parse(opts.body);
  if(String(url).endsWith('/companion_finish')){finished=b;return Response.json({request:{status:'failed'},wallet:{available:475}});}
  return Response.json(b.p_action==='submit'?{_work:{fence:rid,context:{}}}:{request:{status:'failed'},wallet:{available:475}});
 }});
 const response=await h(request({action:'submit',request_id:rid,conversation_id:rid,question:'Hello'}));
 assert.equal(response.status,200);assert.equal(finished.p_fence,rid);assert.equal(finished.p_result,null);
 assert.equal((await response.json()).wallet.available,475);
});
test('completed retry does not call the provider again',async()=>{
 let generated=0;const h=createHandler({env,provider:()=>({ready:true,generate:async()=>{generated++;}}),fetcher:async(url)=>Response.json(String(url).includes('/auth/')?{id:uid,is_anonymous:false}:{request:{id:rid,status:'completed',answer:'Hello'},wallet:{available:470}})});
 assert.equal((await h(request({action:'submit',request_id:rid,conversation_id:rid,question:'Hello'}))).status,200);assert.equal(generated,0);
});
test('opaque service key stays in apikey and signed paths keep storage prefix',async()=>{
 const serviceKey='sb_secret_example01234567890123456789';let serviceAuthorization;
 const modern=n=>n==='SUPABASE_SECRET_KEYS'?JSON.stringify({default:serviceKey}):env(n);
 const h=createHandler({env:modern,provider:()=>({ready:true}),fetcher:async(url,opts)=>{
  if(String(url).endsWith('/auth/v1/user'))return Response.json({id:uid,is_anonymous:false});
  serviceAuthorization=opts.headers.authorization;
  if(String(url).includes('/object/sign/'))return Response.json({signedURL:'/object/sign/companion-photos/luna/one.png?token=x'});
  return Response.json({photo:{id:rid,_photo_path:'luna/one.png',unlocked:true}});
 }});
 const response=await h(request({action:'photo',photo_id:rid}));
 assert.equal(response.status,200);assert.equal(serviceAuthorization,undefined);
 assert.equal((await response.json()).photo.url,'https://example.supabase.co/storage/v1/object/sign/companion-photos/luna/one.png?token=x');
});
test('signed upload URL is usable and internal paths are not leaked',async()=>{
 const h=createHandler({env,provider:()=>({ready:true}),fetcher:async(url)=>{
  if(String(url).endsWith('/auth/v1/user'))return Response.json({id:uid,is_anonymous:false});
  if(String(url).includes('/object/upload/sign/'))return Response.json({url:'/object/upload/sign/companion-audio/file.m4a?token=x'});
  return Response.json({_upload_path:uid+'/'+rid+'.m4a',path:uid+'/'+rid+'.m4a'});
 }});
 const result=await (await h(request({action:'prepare_audio',request_id:rid}))).json();
 assert.equal(result.upload_url,'https://example.supabase.co/storage/v1/object/upload/sign/companion-audio/file.m4a?token=x');
 assert.equal(result._upload_path,undefined);
});
test('each audio playback request obtains a fresh link after owner-bound RPC',async()=>{
 let signatures=0;const h=createHandler({env,provider:()=>({ready:true}),fetcher:async(url,opts)=>{
  if(String(url).endsWith('/auth/v1/user'))return Response.json({id:uid,is_anonymous:false});
  if(String(url).includes('/object/sign/companion-audio/'))return Response.json({signedURL:'/object/sign/companion-audio/'+uid+'/'+rid+'.m4a?token=fresh'+(++signatures)});
  const b=JSON.parse(opts.body);assert.equal(b.p_action,'audio');assert.equal(b.p_user_id,uid);assert.equal(b.p_payload.entry_id,rid);
  return Response.json({_audio_path:uid+'/'+rid+'.m4a',audio_duration:1});
 }});
 const first=await (await h(request({action:'audio',entry_id:rid}))).json();const second=await (await h(request({action:'audio',entry_id:rid}))).json();
 assert.notEqual(first.audio_url,second.audio_url);assert.equal(first._audio_path,undefined);assert.equal(signatures,2);
});
