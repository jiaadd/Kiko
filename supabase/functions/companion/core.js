import {validateRequest,UUID,failure,scorePhoto} from './logic.js';
const HEADERS={'content-type':'application/json; charset=utf-8','cache-control':'no-store'};
const ERRORS={invalid_request:[400,'Check the request fields.'],invalid_api_key:[401,'Invalid API key.'],invalid_session:[401,'Please log in again.'],not_found:[404,'This item is no longer available.'],age_required:[403,'You must be 18 or older to continue.'],consent_required:[403,'Review the data sharing information to continue.'],role_required:[409,'Choose a companion first.'],request_conflict:[409,'This request was already used. Refresh before trying again.'],request_in_progress:[409,'A reply is already in progress.'],insufficient_diamonds:[409,'You need more available Diamonds.'],quote_changed:[409,'The available photos changed. Please choose a new offer.'],invalid_audio:[400,'The recording could not be confirmed. Please record again.'],rate_limited:[429,'Please take a short break before sending more messages.'],provider_unavailable:[503,'Replies are temporarily unavailable. Please try again later.'],companion_unavailable:[503,'The result could not be confirmed. Check its status before trying again.'],method_not_allowed:[405,'Use POST.']};
function decode(s){return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(s.replaceAll('-','+').replaceAll('_','/').padEnd(Math.ceil(s.length/4)*4,'=')),c=>c.charCodeAt(0))));}
function validKey(v,kind){if(typeof v!=='string')return false;if(v.startsWith(kind==='public'?'sb_publishable_':'sb_secret_'))return v.length>20;try{return decode(v.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}}
function resolveKey(env,modern,legacy,kind){const value=env(modern);if(value){try{const key=JSON.parse(value).default;return validKey(key,kind)?key:null;}catch{return null;}}const key=env(legacy);return validKey(key,kind)?key:null;}
async function same(a,b){const hash=async s=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));const x=await hash(a),y=await hash(b);return x.reduce((n,v,i)=>n|(v^y[i]),0)===0;}
async function body(request){
 if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??'')||!request.body)failure();
 const reader=request.body.getReader();const chunks=[];let length=0;
 for(;;){const {done,value}=await reader.read();if(done)break;length+=value.length;if(length>16384){await reader.cancel();failure();}chunks.push(value);}
 const data=new Uint8Array(length);let at=0;for(const chunk of chunks){data.set(chunk,at);at+=chunk.length;}
 try{return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data));}catch{failure();}
}
export function createHandler({env=n=>Deno.env.get(n),fetcher=fetch,provider}={}){
 return async request=>{try{
  if(request.method!=='POST')failure('method_not_allowed');
  const secret=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret'),pub=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public'),base=env('SUPABASE_URL');
  if(!secret||!pub||!base)failure('companion_unavailable');
  const api=request.headers.get('apikey')??'';if(api.length>4096)failure('invalid_api_key');
  let accepted=await same(api,pub);const legacy=env('SUPABASE_ANON_KEY');if(validKey(legacy,'public'))accepted=accepted||await same(api,legacy);if(!accepted)failure('invalid_api_key');
  const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)failure('invalid_session');
  async function call(path,payload,auth=false,method='POST'){
   let response,data;try{response=await fetcher(new URL(path,base),{method:auth?'GET':method,headers:{apikey:auth?pub:secret,'content-type':'application/json',...(auth?{authorization:`Bearer ${token}`}:(secret.startsWith('sb_secret_')?{}:{authorization:`Bearer ${secret}`}))},...(auth?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(15000)});data=await response.json();}catch{failure('companion_unavailable');}
   if(!response.ok){if(auth||response.status===401)failure('invalid_session');failure(Object.hasOwn(ERRORS,data?.message)?data.message:'companion_unavailable');}return data;
  }
  const user=await call('/auth/v1/user',undefined,true);let claims;try{claims=decode(token.split('.')[1]);}catch{failure('invalid_session');}
  if(!UUID.test(user.id??'')||user.is_anonymous===true||claims.sub!==user.id||claims.role!=='authenticated'||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000)failure('invalid_session');
  const b=await body(request);validateRequest(b);
  if(b.action==='submit')b.question=b.question.trim();
  if(b.audio_path&&!b.audio_path.startsWith(user.id+'/'))failure('invalid_audio');
  const service=provider();const {action,...payload}=b;
  const rpc=(a,p)=>call('/rest/v1/rpc/companion_action',{p_user_id:user.id,p_session_id:claims.session_id,p_action:a,p_payload:p,p_provider_ready:service.ready===true,p_token_expires:new Date(claims.exp*1000).toISOString()});
  let result=await rpc(action,payload);
  if(result._work){
   const fence=result._work.fence;
   const finish=(value,error)=>call('/rest/v1/rpc/companion_finish',{p_user_id:user.id,p_request_id:b.request_id,p_fence:fence,p_result:value,p_error:error});
   let output;try{output=await service.generate(result._work.context,b.question);}catch{result=await finish(null,'generation_failed');}
   if(output!==undefined){try{result=await finish(output,null);}catch{try{await finish(null,'save_uncertain');}catch{}failure('companion_unavailable');}}
   if(result._invalid_session)failure('invalid_session');
   result=await rpc('status',{request_id:b.request_id});
  }
  const storageURL=value=>{const raw=value.startsWith('/object/')?'/storage/v1'+value:value;const url=new URL(raw,base+'/storage/v1/');if(url.origin!==new URL(base).origin||!url.pathname.startsWith('/storage/v1/'))failure('companion_unavailable');return url.href;};
  const encodePath=p=>p.split('/').map(encodeURIComponent).join('/');
  if(result._upload_path){const data=await call('/storage/v1/object/upload/sign/companion-audio/'+encodePath(result._upload_path),{});if(typeof data.url!=='string')failure('companion_unavailable');result.upload_url=storageURL(data.url);}
  if(result._discard_audio){try{await call('/storage/v1/object/companion-audio',{prefixes:[result._discard_audio]},false,'DELETE');}catch{/* Durable discarded row remains eligible for cleanup. */}}
  async function hydrate(value){
   if(Array.isArray(value))return await Promise.all(value.map(hydrate));
   if(!value||typeof value!=='object')return value;
   const out={};for(const [k,v] of Object.entries(value))if(!k.startsWith('_'))out[k]=await hydrate(v);
   for(const [key,bucket,target] of [['_photo_path','companion-photos','url'],['_audio_path','companion-audio','audio_url']]){
    if(typeof value[key]==='string'){
     try{const signed=await call('/storage/v1/object/sign/'+bucket+'/'+encodePath(value[key]),{expiresIn:300});const relative=signed.signedURL??signed.signedUrl;if(typeof relative==='string')out[target]=storageURL(relative);}catch{out.media_unavailable=true;}
    }
   }
   return out;
  }
  result=await hydrate(result);
  if(action==='photos'&&Array.isArray(result.items))result.items=result.items.filter(p=>scorePhoto(p,b.criteria)>0).sort((a,c)=>scorePhoto(c,b.criteria)-scorePhoto(a,b.criteria));
  return new Response(JSON.stringify(result),{status:200,headers:HEADERS});
 }catch(error){const code=Object.hasOwn(ERRORS,error?.code)?error.code:'companion_unavailable';const [status,message]=ERRORS[code];return new Response(JSON.stringify({code,message}),{status,headers:HEADERS});}};
}
