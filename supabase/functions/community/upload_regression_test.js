// Mocked transport only: exercises the real Edge handler without network or credentials.
import {createHandler} from './index.js';
function equal(a,b){if(JSON.stringify(a)!==JSON.stringify(b))throw Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);}
function assert(value){if(!value)throw Error('Assertion failed');}
const uid='11111111-1111-4111-8111-111111111111',sid='22222222-2222-4222-8222-222222222222',id='33333333-3333-4333-8333-333333333333';
const enc=o=>btoa(JSON.stringify(o)).replaceAll('=','').replaceAll('+','-').replaceAll('/','_');
const token=`${enc({alg:'HS256'})}.${enc({sub:uid,session_id:sid,exp:4102444800})}.fake`;
const env=n=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:'{"default":"sb_publishable_test"}',SUPABASE_SECRET_KEYS:'{"default":"sb_secret_test"}'}[n]);
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{'content-type':'application/json'}});
const missing={statusCode:'404',error:'not_found',message:'Object not found',code:'NoSuchKey'};
const manifest={id,status:'draft',_upload:{video_path:`${uid}/${id}/video.mp4`,cover_path:`${uid}/${id}/cover.jpg`,video_bytes:12,cover_bytes:3}};
const prepare={action:'prepare_upload',id,caption:'',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3};
function fixture({headStatus=400,info=()=>json(missing,400),existingVideo=false,badSize=false,badMime=false,badMagic=false,signerRace=false}={}) {
 const calls=[];let raced=false;
 const handler=createHandler({env,fetcher:async(url,options)=>{
  const path=new URL(url).pathname;calls.push({path,options});
  if(path==='/auth/v1/user')return json({id:uid});
  if(path==='/rest/v1/rpc/community_action')return json(manifest);
  equal(options.headers.apikey,'sb_secret_test');assert(!Object.hasOwn(options.headers,'authorization'));
  const video=path.endsWith('video.mp4'),exists=video&&(existingVideo||raced);
  if(options.method==='HEAD')return exists?new Response(null,{headers:{'content-length':badSize?'13':'12','content-type':badMime?'application/octet-stream':'video/mp4'}}):new Response(null,{status:headStatus});
  if(path.includes('/info/authenticated/')) {equal(options.method,'GET');return info();}
  if(options.method==='GET') {
   equal(options.headers.Range,'bytes=0-15');assert(exists);
   return new Response(new Uint8Array([0,0,0,24,badMagic?0:102,116,121,112,105,115,111,109]),{status:206});
  }
  assert(path.includes('/upload/sign/'));equal(options.method,'POST');equal(options.headers['x-upsert'],'false');equal(JSON.parse(options.body),{});
  if(signerRace&&video&&!raced){raced=true;return json({code:'KeyAlreadyExists'},409);}
  return json({url:`/object/upload/sign/kiko-videos/${uid}/${id}/${video?'video.mp4':'cover.jpg'}?token=fake`});
 }});
 return {calls,run:async(body=prepare)=>handler(new Request('https://example.supabase.co/functions/v1/community',{method:'POST',headers:{'content-type':'application/json',apikey:'sb_publishable_test',authorization:`Bearer ${token}`},body:JSON.stringify(body)}))};
}
Deno.test('Legacy HEAD400 with exact NoSuchKey info authorizes two no-upsert uploads',async()=>{
 const {run,calls}=fixture();const r=await run();equal(r.status,200);const body=await r.json();
 equal(body.id,id);equal(body.video_uploaded,false);equal(body.cover_uploaded,false);
 equal(body.video_upload.headers,{'content-type':'video/mp4','x-upsert':'false'});equal(body.cover_upload.headers,{'content-type':'image/jpeg','x-upsert':'false'});
 equal(body.video_upload.method,'PUT');equal(body.cover_upload.method,'PUT');assert(!JSON.stringify(body).includes('sb_secret_test'));
 equal(calls.filter(c=>c.path.includes('/info/authenticated/')).map(c=>c.path),[`/storage/v1/object/info/authenticated/kiko-videos/${uid}/${id}/video.mp4`,`/storage/v1/object/info/authenticated/kiko-videos/${uid}/${id}/cover.jpg`]);
 equal(calls.filter(c=>c.path.includes('/upload/sign/')).length,2);
});
Deno.test('Legacy confirmed missing media on submit stays incomplete and never submits',async()=>{
 const {run,calls}=fixture();const r=await run({action:'submit',id});equal(r.status,400);equal((await r.json()).code,'upload_incomplete');
 equal(calls.filter(c=>c.path==='/rest/v1/rpc/community_action').map(c=>JSON.parse(c.options.body).p_action),['upload_manifest']);assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
// Each literal input catches widening the missing classifier to an unrelated failure.
for(const [name,info] of [
 ['generic400',()=>json({statusCode:'400',error:'Bad Request',code:'InvalidRequest'},400)],
 ['auth403',()=>json(missing,403)],
 ['unavailable503',()=>json(missing,503)],
 ['bucket missing',()=>json({...missing,code:'NoSuchBucket'},400)],
 ['wrong error',()=>json({...missing,error:'AccessDenied'},400)],
 ['wrong statusCode',()=>json({...missing,statusCode:'403'},400)],
 ['missing code',()=>json({statusCode:'404',error:'not_found'},400)],
 ['HTTP200 error envelope',()=>json(missing)],
 ['malformed JSON',()=>new Response('{',{status:400,headers:{'content-type':'application/json'}})],
 ['oversized JSON',()=>json({...missing,padding:'x'.repeat(4096)},400)],
 ['non JSON response',()=>new Response(JSON.stringify(missing),{status:400,headers:{'content-type':'text/plain'}})],
 ['network failure',()=>{throw Error('private upstream failure');}],
]) Deno.test(`Legacy diagnostic ${name} fails closed without signed targets`,async()=>{
 const {run,calls}=fixture({info});const r=await run();equal(r.status,503);equal(await r.json(),{code:'media_unavailable',message:'Media is temporarily unavailable.'});assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
for(const headStatus of [401,403,500]) Deno.test(`HEAD${headStatus} never uses missing diagnostic or signer`,async()=>{
 const {run,calls}=fixture({headStatus});const r=await run();equal(r.status,503);assert(!calls.some(c=>c.path.includes('/info/')||c.path.includes('/upload/sign/')));
});
Deno.test('Legacy missing cover retains and validates existing video without overwrite',async()=>{
 const {run,calls}=fixture({existingVideo:true});const r=await run();equal(r.status,200);const body=await r.json();equal(body.video_uploaded,true);equal(body.video_upload,null);equal(body.cover_uploaded,false);
 equal(calls.filter(c=>c.path.includes('/upload/sign/')).map(c=>c.path.endsWith('cover.jpg')),[true]);assert(calls.some(c=>c.options.headers.Range==='bytes=0-15'));
});
for(const [name,options,code] of [['size',{badSize:true},'upload_incomplete'],['MIME',{badMime:true},'upload_incomplete'],['magic',{badMagic:true},'invalid_media']]) Deno.test(`Existing video ${name} mismatch never authorizes overwrite`,async()=>{
 const {run,calls}=fixture({existingVideo:true,...options});const r=await run();equal(r.status,400);equal((await r.json()).code,code);assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
Deno.test('Legacy missing then signer race validates retained video and signs only cover',async()=>{
 const {run,calls}=fixture({signerRace:true});const r=await run();equal(r.status,200);const body=await r.json();equal(body.video_upload,null);equal(body.video_uploaded,true);equal(body.cover_uploaded,false);
 equal(calls.filter(c=>c.options.method==='HEAD'&&c.path.endsWith('video.mp4')).length,2);assert(calls.some(c=>c.options.headers.Range==='bytes=0-15'));
});
Deno.test('HEAD400 with HTTP404 exact object info remains a confirmed missing object',async()=>{
 const {run}=fixture({info:()=>json(missing,404)});const r=await run();equal(r.status,200);equal((await r.json()).video_uploaded,false);
});
Deno.test('Oversized chunked diagnostic is cancelled without authorizing any upload',async()=>{
 let cancelled=false;
 const info=()=>new Response(new ReadableStream({start(controller){controller.enqueue(new TextEncoder().encode(JSON.stringify({...missing,padding:'x'.repeat(4096)})));},cancel(){cancelled=true;}}),{status:400,headers:{'content-type':'application/json'}});
 const {run,calls}=fixture({info});const r=await run();equal(r.status,503);equal((await r.json()).code,'media_unavailable');assert(cancelled);assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
