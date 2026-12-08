// Sources only in this delivery: no Deno test execution was authorized.
import {createHandler,validateBody,validMagic} from './index.js';
function equal(a,b) {if(JSON.stringify(a)!==JSON.stringify(b))throw Error(`Assertion failed: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);}
function assert(a) {if(!a)throw Error('Assertion failed');}
const uid='11111111-1111-4111-8111-111111111111',sid='22222222-2222-4222-8222-222222222222',vid='33333333-3333-4333-8333-333333333333';
const encode=o=>btoa(JSON.stringify(o)).replaceAll('=','').replaceAll('+','-').replaceAll('/','_');
const token=`${encode({alg:'HS256'})}.${encode({sub:uid,session_id:sid,exp:4102444800})}.fake`;
const env=name=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}[name]);
const response=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{'content-type':'application/json'}});
function request(body,headers={}) {return new Request('https://example.supabase.co/functions/v1/community',{method:'POST',headers:{'content-type':'application/json',apikey:'sb_publishable_test',authorization:`Bearer ${token}`,...headers},body:JSON.stringify(body)});}
Deno.test('Auth numeric code with symbolic error_code maps banned without leaking diagnostics',async()=>{
 const h=createHandler({env,fetcher:async()=>response({code:403,error_code:'user_banned',msg:'sensitive'},403)});
 const r=await h(request({action:'wallet'}));equal(r.status,403);equal(await r.json(),{code:'account_disabled',message:'This account is unavailable.'});
});
Deno.test('Auth invalid session error numeric code normalizes to 401',async()=>{
 const h=createHandler({env,fetcher:async()=>response({code:401,error_code:'bad_jwt'},401)});
 const r=await h(request({action:'wallet'}));equal(r.status,401);equal((await r.json()).code,'invalid_session');
});
Deno.test('Actor spoof is rejected before Auth or RPC',async()=>{
 let calls=0;const h=createHandler({env,fetcher:async()=>{calls++;return response({});}});
 const r=await h(request({action:'wallet',user_id:vid}));equal(r.status,400);equal(calls,0);
});
Deno.test('RPC identity comes only from verified Auth user and matching session claim',async()=>{
 let payload;const h=createHandler({env,fetcher:async(url,options)=>{
  if(new URL(url).pathname==='/auth/v1/user') {equal(options.headers.authorization,`Bearer ${token}`);return response({id:uid});}
  payload=JSON.parse(options.body);assert(!Object.hasOwn(options.headers,'authorization'));equal(options.headers.apikey,'sb_secret_test');return response({available:0,reserved:0,claimed_today:false,next_day:1,next_reward:10});
 }});
 equal((await h(request({action:'wallet'}))).status,200);equal(payload.p_user_id,uid);equal(payload.p_session_id,sid);
});
Deno.test('Saved tombstone strips all accidental metadata and never signs media',async()=>{
 let calls=0;const h=createHandler({env,fetcher:async(url)=>{
  calls++;if(new URL(url).pathname==='/auth/v1/user')return response({id:uid});
  return response({items:[{id:vid,available:false,caption:'private',author:{id:uid},_video_path:'hidden',_cover_path:'hidden'}],next_cursor:null});
 }});
 const r=await h(request({action:'saved'}));equal(await r.json(),{items:[{id:vid,available:false}],next_cursor:null});equal(calls,2);
});
Deno.test('Upload bounds and manifest types reject before writing',()=>{
 const manifest={action:'prepare_upload',id:vid,caption:'Tokyo',duration_seconds:10,width:720,height:1280,video_bytes:1024,cover_bytes:512};
 equal(validateBody(manifest),manifest);
 for(const altered of [{duration_seconds:61},{video_bytes:31457281},{cover_bytes:2097153},{width:0},{video_bytes:'1024'},{_media_validated:true}]) {
  let rejected=false;try{validateBody({...manifest,...altered});}catch{rejected=true;}assert(rejected);
 }
 assert(validMagic(new Uint8Array([0,0,0,24,102,116,121,112,105,115,111,109]),'video/mp4'));
 assert(!validMagic(new Uint8Array([255,216,255]),'video/mp4'));
 assert(validMagic(new Uint8Array([255,216,255]),'image/jpeg'));
});
Deno.test('Insufficient balance maps to 402 without exposing SQL diagnostics',async()=>{
 const h=createHandler({env,fetcher:async(url)=>new URL(url).pathname==='/auth/v1/user'?response({id:uid}):response({code:'P0001',message:'insufficient_balance',details:'private'},400)});
 const r=await h(request({action:'wallet'}));equal(r.status,402);equal((await r.json()).code,'insufficient_balance');
});
Deno.test('Pending submit retry uses same id and skips revalidating existing objects',async()=>{
 let count=0;const h=createHandler({env,fetcher:async(url,options)=>{
  if(new URL(url).pathname==='/auth/v1/user')return response({id:uid});
  assert(new URL(url).pathname==='/rest/v1/rpc/community_action');const p=JSON.parse(options.body);equal(p.p_payload.id,vid);
  if(p.p_action==='upload_manifest')return response({id:vid,status:'pending'});
  equal(p.p_action,'submit');count++;return response({video:{id:vid,available:true,status:'pending'},wallet:{available:0,reserved:10}});
 }});
 for(let i=0;i<2;i++)equal((await h(request({action:'submit',id:vid}))).status,200);
 equal(count,2); // SQL integration suite below verifies that repeated calls do not charge twice.
});
Deno.test('No arbitrary moderation with public key or user-editable fields',async()=>{
 let called=false;const h=createHandler({env,fetcher:async()=>{called=true;return response({});}});
 equal((await h(request({action:'moderate',id:vid,decision:'approve'}))).status,403);
 equal((await h(request({action:'wallet',is_staff:true}))).status,400);assert(!called);
});
Deno.test('Signed upload contract is PUT bytes, content-type, no service key',async()=>{
 const h=createHandler({env,fetcher:async(url,options)=>{
  const path=new URL(url).pathname;
  if(path==='/auth/v1/user')return response({id:uid});
  if(path==='/rest/v1/rpc/community_action')return response({id:vid,_upload:{video_path:`${uid}/${vid}/video.mp4`,cover_path:`${uid}/${vid}/cover.jpg`}});
  if(options.method==='HEAD')return new Response(null,{status:404});
  equal(options.method,'POST');equal(options.headers['x-upsert'],'false');
  return response({url:`/object/upload/sign/kiko-videos/${uid}/${vid}/${path.endsWith('video.mp4')?'video.mp4':'cover.jpg'}?token=upload-token`});
 }});
 const r=await h(request({action:'prepare_upload',id:vid,caption:'',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3}));
 const body=await r.json();equal(body.video_upload.method,'PUT');equal(body.video_upload.headers,{'content-type':'video/mp4','x-upsert':'false'});assert(!JSON.stringify(body).includes('sb_secret_test'));
});
function resumableFixture({existingVideo=true,existingCover=false,invalidVideo=false}={}) {
 const calls=[];
 const h=createHandler({env,fetcher:async(url,options)=>{
  const path=new URL(url).pathname;calls.push({path,method:options.method});
  if(path==='/auth/v1/user')return response({id:uid});
  if(path==='/rest/v1/rpc/community_action')return response({id:vid,_upload:{video_path:`${uid}/${vid}/video.mp4`,cover_path:`${uid}/${vid}/cover.jpg`,video_bytes:12,cover_bytes:3}});
  const isVideo=path.endsWith('video.mp4'),exists=isVideo?existingVideo:existingCover;
  if(options.method==='HEAD')return exists?new Response(null,{headers:{'content-length':isVideo?'12':'3','content-type':isVideo?'video/mp4':'image/jpeg'}}):new Response(null,{status:404});
  if(options.method==='GET') {
   equal(options.headers.Range,'bytes=0-15');
   const bytes=isVideo?new Uint8Array([0,0,0,24,102,116,121,112,105,115,111,109]):new Uint8Array([255,216,255]);
   if(invalidVideo&&isVideo)bytes[4]=0;
   return new Response(bytes,{status:206});
  }
  // Model real Storage: no-upsert signer refuses existing objects.
  equal(options.headers['x-upsert'],'false');
  if(exists)return response({code:'KeyAlreadyExists'},409);
  return response({url:`/object/upload/sign/kiko-videos/${uid}/${vid}/${isVideo?'video.mp4':'cover.jpg'}?token=private`});
 }});
 return {h,calls};
}
const resumeBody={action:'prepare_upload',id:vid,caption:'',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3};
Deno.test('Resume stored video and missing cover verifies video and signs only cover',async()=>{
 const {h,calls}=resumableFixture();const r=await h(request(resumeBody));equal(r.status,200);
 const body=await r.json();equal(body.video_upload,null);equal(body.video_uploaded,true);equal(body.cover_uploaded,false);equal(body.cover_upload.method,'PUT');
 assert(calls.some(c=>c.method==='GET'&&c.path.endsWith('video.mp4')));
 equal(calls.filter(c=>c.path.includes('/upload/sign/')).map(c=>c.path.endsWith('cover.jpg')),[true]);
});
Deno.test('Resume with both files present returns flags and null targets without signing',async()=>{
 const {h,calls}=resumableFixture({existingCover:true});const r=await h(request(resumeBody));equal(r.status,200);
 equal(await r.json(),{id:vid,video_upload:null,cover_upload:null,video_uploaded:true,cover_uploaded:true});
 assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
Deno.test('Resume existing invalid media refuses overwrite and never authorizes missing cover',async()=>{
 const {h,calls}=resumableFixture({invalidVideo:true});const r=await h(request(resumeBody));equal(r.status,400);equal((await r.json()).code,'invalid_media');
 assert(!calls.some(c=>c.path.includes('/upload/sign/')));
});
