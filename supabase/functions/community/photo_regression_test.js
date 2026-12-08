// Real community Edge handler with controlled Auth/RPC/Storage transport. No network.
import {createHandler,validateBody} from './index.js';
function equal(actual,expected){if(JSON.stringify(actual)!==JSON.stringify(expected))throw Error(`${JSON.stringify(actual)} != ${JSON.stringify(expected)}`);}
function assert(value,message='Assertion failed'){if(!value)throw Error(message);}
const uid='11111111-1111-4111-8111-111111111111',sid='22222222-2222-4222-8222-222222222222',id='33333333-3333-4333-8333-333333333333';
const enc=o=>btoa(JSON.stringify(o)).replaceAll('=','').replaceAll('+','-').replaceAll('/','_');
const token=`${enc({alg:'HS256'})}.${enc({sub:uid,session_id:sid,exp:4102444800})}.fake`;
const env=n=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:'{"default":"sb_publishable_test"}',SUPABASE_SECRET_KEYS:'{"default":"sb_secret_test"}'}[n]);
const json=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json'}});
const path=n=>`${uid}/${id}/image-${n}.jpg`;
const photos=[{path:path(1),bytes:3,width:1200,height:800},{path:path(2),bytes:4,width:800,height:1200}];
const prepare={action:'prepare_upload',id,caption:'Two views',destination_id:'JP-TYO',media_type:'image',images:[{bytes:3,width:1200,height:800},{bytes:4,width:800,height:1200}]};
const available={id,available:true,status:'pending',media_type:'image',image_urls:[],cover_url:null,video_url:null,duration_seconds:0,_cover_path:path(1),_video_path:null,_image_paths:[path(1),path(2)]};
function fixture({existing=[],mismatch=null,race=false,status='draft',result=null,readFailure=null}={}){
 const calls=[];let raced=false;
 const handler=createHandler({env,fetcher:async(url,options)=>{
  const endpoint=new URL(url).pathname;calls.push({endpoint,options});
  if(endpoint==='/auth/v1/user')return json({id:uid});
  equal(options.headers.apikey,'sb_secret_test');assert(!Object.hasOwn(options.headers,'authorization'));
  if(endpoint==='/rest/v1/rpc/community_action'){
   const payload=JSON.parse(options.body);equal(payload.p_user_id,uid);equal(payload.p_session_id,sid);
   if(payload.p_action==='prepare_upload'||payload.p_action==='upload_manifest')return json({id,status,media_type:'image',_upload:{images:photos}});
   if(payload.p_action==='submit'){equal(payload.p_payload._media_validated,true);return json(result??{video:available,wallet:{available:10,reserved:10}});}
   return json(result??{video:available});
  }
  const number=endpoint.endsWith('image-1.jpg')?1:2;
  const exists=existing.includes(number)||(raced&&number===1);
  if(options.method==='HEAD')return exists?new Response(null,{headers:{'content-length':mismatch==='size'&&number===2?'5':String(photos[number-1].bytes),'content-type':mismatch==='mime'&&number===2?'video/mp4':'image/jpeg'}}):new Response(null,{status:404});
  if(options.method==='GET'){
   equal(options.headers.Range,'bytes=0-15');assert(exists);
   return new Response(new Uint8Array(mismatch==='magic'&&number===2?[0,0,0,0]:number===1?[255,216,255]:[255,216,255,0]),{status:206});
  }
  if(endpoint.includes('/upload/sign/')){
   equal(options.headers['x-upsert'],'false');equal(JSON.parse(options.body),{});
   if(race&&number===1&&!raced){raced=true;return json({code:'KeyAlreadyExists'},409);}
   return json({url:`/object/upload/sign/kiko-videos/${path(number)}?token=upload`});
  }
  if(endpoint==='/storage/v1/object/kiko-videos'&&options.method==='DELETE')return json({});
  assert(endpoint.includes('/sign/kiko-videos/'));equal(JSON.parse(options.body),{expiresIn:60});
  if(readFailure===number)return json({error:'private upstream failure'},503);
  return json({signedURL:`/object/sign/kiko-videos/${path(number)}?token=read`});
 }});
 return {calls,run:body=>handler(new Request('https://example.supabase.co/functions/v1/community',{method:'POST',headers:{'content-type':'application/json',apikey:'sb_publishable_test',authorization:`Bearer ${token}`},body:JSON.stringify(body)}))};
}
Deno.test('Photo preparation accepts 1–9 ordered JPEG manifest entries without video fields',()=>{
 equal(validateBody(prepare),prepare);
 equal(validateBody({...prepare,images:Array.from({length:9},()=>({bytes:8388608,width:8192,height:1}))}).images.length,9);
});
for(const [name,alter] of [
 ['zero images',{images:[]}],['ten images',{images:Array(10).fill({bytes:3,width:1,height:1})}],['fractional byte size',{images:[{bytes:3.5,width:1,height:1}]}],
 ['oversized image',{images:[{bytes:8388609,width:1,height:1}]}],['zero dimension',{images:[{bytes:3,width:0,height:1}]}],['manifest path injection',{images:[{bytes:3,width:1,height:1,path:'other/hidden.jpg'}]}],
 ['server attestation',{_media_validated:true}],['mixed video fields',{video_bytes:12}],['unknown media type',{media_type:'gif'}],['image array on video',{media_type:'video'}]
])Deno.test(`Photo preparation rejects ${name} before Auth`,async()=>{
 const {run,calls}=fixture();const r=await run({...prepare,...alter});equal(r.status,400);equal(calls.length,0);
});
Deno.test('Photo prepare returns ordered no-upsert targets with no secret or raw paths',async()=>{
 const {run}=fixture();const r=await run(prepare);equal(r.status,200);const body=await r.json();
 equal(Object.keys(body).sort(),['id','image_uploaded','image_uploads','media_type']);equal(body.media_type,'image');equal(body.image_uploaded,[false,false]);
 equal(body.image_uploads.map(x=>({method:x.method,headers:x.headers})),[{method:'PUT',headers:{'content-type':'image/jpeg','x-upsert':'false'}},{method:'PUT',headers:{'content-type':'image/jpeg','x-upsert':'false'}}]);
 assert(body.image_uploads[0].url.includes('/image-1.jpg?'));assert(body.image_uploads[1].url.includes('/image-2.jpg?'));assert(!JSON.stringify(body).includes('sb_secret_test'));assert(!Object.hasOwn(body,'_upload'));
});
Deno.test('Photo resume validates retained first image and signs only missing second image',async()=>{
 const {run,calls}=fixture({existing:[1]});const r=await run(prepare);equal(r.status,200);const body=await r.json();
 equal(body.image_uploaded,[true,false]);equal(body.image_uploads[0],null);assert(body.image_uploads[1].url.includes('/image-2.jpg?'));
 equal(calls.filter(x=>x.endpoint.includes('/upload/sign/')).map(x=>x.endpoint.endsWith('image-2.jpg')),[true]);
});
Deno.test('Photo signer race revalidates retained JPEG and keeps its target null',async()=>{
 const {run}=fixture({race:true});const r=await run(prepare);equal(r.status,200);const body=await r.json();equal(body.image_uploaded,[true,false]);equal(body.image_uploads[0],null);
});
for(const [name,mismatch,want] of [['stored size','size','upload_incomplete'],['stored MIME','mime','upload_incomplete'],['JPEG signature','magic','invalid_media']])Deno.test(`Photo submit rejects second-image ${name} before financial submit`,async()=>{
 const {run,calls}=fixture({existing:[1,2],mismatch});const r=await run({action:'submit',id});equal(r.status,400);equal((await r.json()).code,want);
 equal(calls.filter(x=>x.endpoint==='/rest/v1/rpc/community_action').map(x=>JSON.parse(x.options.body).p_action),['upload_manifest']);
});
Deno.test('Photo submit requires every image before attestation and signs ordered image reads for 60s',async()=>{
 const {run,calls}=fixture({existing:[1,2]});const r=await run({action:'submit',id});equal(r.status,200);const body=await r.json();
 equal(body.video.image_urls,[`https://example.supabase.co/storage/v1/object/sign/kiko-videos/${path(1)}?token=read`,`https://example.supabase.co/storage/v1/object/sign/kiko-videos/${path(2)}?token=read`]);
 equal(body.video.cover_url,body.video.image_urls[0]);equal(body.video.video_url,null);assert(!JSON.stringify(body).includes('_image_paths'));
 equal(calls.filter(x=>x.options.method==='HEAD').map(x=>x.endpoint.endsWith('image-1.jpg')),[true,false]);
});
for(const action of ['feed','mine','saved','like','save','detail'])Deno.test(`Photo ${action} signs images and safely nulls one failed signature`,async()=>{
 const result=['feed','mine','saved'].includes(action)?{items:[available],next_cursor:null}:{video:available};
 const {run}=fixture({result,readFailure:2});const r=await run({action,...(['feed','mine','saved'].includes(action)?{}:{id}),...(['like','save'].includes(action)?{value:true}:{})});equal(r.status,200);
 const body=await r.json(),post=body.video??body.items[0];equal(post.image_urls,[`https://example.supabase.co/storage/v1/object/sign/kiko-videos/${path(1)}?token=read`,null]);
 assert(!JSON.stringify(body).includes('_image_paths'));equal(post.media_type,'image');
});
Deno.test('Photo Saved tombstone never leaks or signs image paths',async()=>{
 const {run,calls}=fixture({result:{items:[{...available,available:false}],next_cursor:null}});const r=await run({action:'saved'});equal(await r.json(),{items:[{id,available:false}],next_cursor:null});equal(calls.length,2);
});
Deno.test('Deleting a photo post sends every server-derived path to Storage cleanup once',async()=>{
 const {run,calls}=fixture({result:{ok:true,_cleanup:[path(1),path(2)]}});const r=await run({action:'delete_video',id});equal(r.status,200);equal(await r.json(),{ok:true});
 equal(calls.filter(x=>x.options.method==='DELETE').map(x=>JSON.parse(x.options.body)),[{prefixes:[path(1),path(2)]}]);
});
