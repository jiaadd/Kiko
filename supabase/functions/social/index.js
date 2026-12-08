const encoder = new TextEncoder();
const decoder = new TextDecoder();
const MAX_BODY = 1500 * 1024;
const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };

function reply(status, value) {
  return new Response(JSON.stringify(value), { status, headers: JSON_HEADERS });
}

function failure(status, code, message) {
  return reply(status, { code, message });
}

function bytesToBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function base64UrlToBytes(value) {
  if (!/^[A-Za-z0-9_-]+$/.test(value)) throw new Error("Invalid base64url");
  const padded = value.replaceAll("-", "+").replaceAll("_", "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0));
}

function constantTimeEqual(left, right) {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index++) difference |= left[index] ^ right[index];
  return difference === 0;
}

async function digest(value) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value)));
}

function legacyJwtRole(value) {
  if (typeof value !== "string" || value.split(".").length !== 3) return null;
  try {
    return JSON.parse(decoder.decode(base64UrlToBytes(value.split(".")[1])))?.role ?? null;
  } catch { return null; }
}

function validKey(value, kind) {
  if (typeof value !== "string" || value.length === 0) return false;
  const prefix = kind === "public" ? "sb_publishable_" : "sb_secret_";
  const role = kind === "public" ? "anon" : "service_role";
  return (value.startsWith(prefix) && value.length > prefix.length) || legacyJwtRole(value) === role;
}

function resolveKey(env, modernName, legacyName, kind) {
  const modern = env(modernName);
  if (modern) {
    try {
      const value = JSON.parse(modern)?.default;
      const prefix = kind === "public" ? "sb_publishable_" : "sb_secret_";
      return typeof value === "string" && value.startsWith(prefix) && value.length > prefix.length ? value : null;
    } catch { return null; }
  }
  const legacy = env(legacyName);
  return validKey(legacy, kind) ? legacy : null;
}

async function readBody(request) {
  if (!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get("content-type") ?? "")) return null;
  const contentLength = request.headers.get("content-length");
  if (contentLength !== null && (!/^\d+$/.test(contentLength) || Number(contentLength) > MAX_BODY)) return null;
  if (!request.body) return null;
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > MAX_BODY) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
    const body = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) { body.set(chunk, offset); offset += chunk.length; }
    const parsed = JSON.parse(decoder.decode(body));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

function symbolicUpstreamCode(data) {
  for (const value of [data?.error_code, data?.code]) {
    if (typeof value === "string" && value.trim().length > 0) return value.trim();
  }
  return null;
}


const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ACTIONS={profile:['author_id'],profile_update:['display_name','bio'],avatar_update:['id','image_base64'],cover_update:['id','image_base64'],profile_videos:['author_id','limit','cursor'],followers:['author_id','limit','cursor'],following:['author_id','limit','cursor'],friends:['limit','cursor'],friend_remark_update:['author_id','remark'],blocked:['limit','cursor'],follow:['author_id','value'],block:['author_id','value'],report_user:['id','author_id','reason','details'],report_message:['id','message_id','reason','details'],conversation_open:['author_id'],conversations:['limit','cursor'],messages:['conversation_id','limit','cursor'],send_message:['conversation_id','id','body','image_base64'],call_start:['conversation_id','id','call_type'],call_finish:['conversation_id','id'],message_read:['conversation_id','message_id'],notifications:['filter','limit','cursor'],notification_read:['id'],notifications_read:[],notification_delete:['id'],unread:[]};
class ApiError extends Error {constructor(status,code,message){super(message);this.status=status;this.code=code;}}
const fail=(status,code,message)=>{throw new ApiError(status,code,message);};
const invalid=()=>fail(400,'invalid_input','Check the request fields.');
export function validateBody(body){
 if(!body||typeof body!=='object'||Array.isArray(body))invalid();
 const allowed=Object.hasOwn(ACTIONS,body.action)?ACTIONS[body.action]:null;
 if(!allowed)fail(400,'invalid_action','Unknown social action.');
 if(Object.keys(body).some(k=>k!=='action'&&!allowed.includes(k)))invalid();
 for(const key of ['author_id','conversation_id','message_id','id'])if(allowed.includes(key)&&!UUID.test(body[key]??''))invalid();
 for(const [key,max] of [['display_name',40],['bio',300],['body',2000],['details',1000]])if(body[key]!==undefined&&(typeof body[key]!=='string'||Array.from(body[key]).length>max))invalid();
 if(body.action==='profile_update'&&(typeof body.display_name!=='string'||!body.display_name.trim()||typeof body.bio!=='string'||/[\u0000-\u001f\u007f-\u009f]/.test(body.display_name+body.bio)))invalid();
 if(body.action==='friend_remark_update'&&(typeof body.remark!=='string'||Array.from(body.remark).length>40||/[\u0000-\u001f\u007f-\u009f]/.test(body.remark)))invalid();
 if(body.action==='send_message'&&(typeof body.body!=='string'||(!body.body.trim()&&!body.image_base64)))invalid();
 if(body.action==='call_start'&&!['voice','video'].includes(body.call_type))invalid();
 if(allowed.includes('value')&&typeof body.value!=='boolean')invalid();
 if(body.action.startsWith('report_')&&!['spam','nudity','violence','harassment','misinformation','other'].includes(body.reason))invalid();
 if(body.limit!==undefined&&(!Number.isInteger(body.limit)||body.limit<1||body.limit>20))invalid();
 if(body.filter!==undefined&&!['all','likes','system'].includes(body.filter))invalid();
 if(body.cursor!==undefined&&body.cursor!==null){const c=body.cursor;if(typeof c!=='object'||Array.isArray(c)||Object.keys(c).some(k=>!['timestamp','id'].includes(k))||!UUID.test(c.id??'')||typeof c.timestamp!=='string'||c.timestamp.length>40||!/^\d{4}-\d\d-\d\dT/.test(c.timestamp)||!Number.isFinite(Date.parse(c.timestamp)))invalid();}
 if(['avatar_update','cover_update'].includes(body.action)&&typeof body.image_base64!=='string')invalid();
 if(body.image_base64!==undefined)decodeJPEG(body.image_base64);
 return body;
}
export function decodeJPEG(value){
 if(typeof value!=='string'||value.length>1398104||value.length%4!==0||!/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(value))invalid();
 let bytes;try{bytes=Uint8Array.from(atob(value),c=>c.charCodeAt(0));}catch{invalid();}
 if(bytes.length<5||bytes.length>1048576||bytes[0]!==255||bytes[1]!==216||bytes[2]!==255||bytes.at(-2)!==255||bytes.at(-1)!==217)fail(400,'invalid_media','Choose a JPEG image no larger than 1 MiB.');return bytes;
}
function sqlFailure(data){
 const map={invalid_session:[401,'Please log in again.'],forbidden:[403,'This action is unavailable.'],unavailable:[404,'This content is unavailable.'],invalid_input:[400,'Check the request fields.'],invalid_action:[400,'Unknown social action.'],immutable_conflict:[409,'This request cannot be changed.'],upload_incomplete:[400,'The image upload is incomplete.'],rate_limited:[429,'Too many requests. Please try again later.']};
 const code=Object.hasOwn(map,data?.message)?data.message:null;if(code)fail(map[code][0],code,map[code][1]);
 if(['22P02','22007','22008','22003','23502','23503','23514'].includes(data?.code))invalid();
 if(data?.code==='23505')fail(409,'immutable_conflict','This request cannot be changed.');
 fail(503,'social_unavailable','Social service is unavailable. Please try again later.');
}
export function createHandler({env=name=>Deno.env.get(name),fetcher=fetch}={}){return async request=>{try{
 if(request.method==='OPTIONS')return new Response(null,{status:204});if(request.method!=='POST')return failure(405,'method_not_allowed','Use POST.');
 const publicKey=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public'),serviceKey=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret'),base=env('SUPABASE_URL');
 if(!publicKey||!serviceKey||!base||new URL(base).protocol!=='https:')fail(503,'social_unavailable','Social service is unavailable.');
 const supplied=request.headers.get('apikey')??'';if(supplied.length>4096)fail(401,'invalid_api_key','Invalid API key.');
 const equal=async(a,b)=>constantTimeEqual(await digest(a),await digest(b));let accepted=Number(await equal(supplied,publicKey));const legacy=env('SUPABASE_ANON_KEY');if(validKey(legacy,'public'))accepted|=Number(await equal(supplied,legacy));if(!accepted)fail(401,'invalid_api_key','Invalid API key.');
 const body=await readBody(request);if(!body)fail(400,'invalid_request','Send a JSON object no larger than 1500 KiB.');validateBody(body);
 async function call(path,{method='POST',payload,bytes,headers={}}={}){try{return await fetcher(new URL(path,base),{method,headers:{apikey:serviceKey,...(payload===undefined?{}:{'content-type':'application/json'}),...headers},...(bytes?{body:bytes}:payload===undefined?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(15000)});}catch{fail(503,'social_unavailable','Social service is unavailable.');}}
 const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)fail(401,'invalid_session','Please log in again.');
 const auth=await call('/auth/v1/user',{method:'GET',headers:{apikey:publicKey,authorization:`Bearer ${token}`}});let user;try{user=await auth.json();}catch{fail(503,'auth_unavailable','Account service is unavailable.');}
 if(!auth.ok){if(auth.status===429)fail(429,'rate_limited','Too many requests. Please try again later.');if(symbolicUpstreamCode(user)==='user_banned')fail(403,'account_disabled','This account is unavailable.');if(auth.status>=500)fail(503,'auth_unavailable','Account service is unavailable.');fail(401,'invalid_session','Please log in again.');}
 let claims;try{claims=JSON.parse(decoder.decode(base64UrlToBytes(token.split('.')[1])));}catch{fail(401,'invalid_session','Please log in again.');}
 if(!UUID.test(user?.id??'')||claims.sub!==user.id||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000)fail(401,'invalid_session','Please log in again.');
 async function rpc(action,payload){const response=await call('/rest/v1/rpc/social_action',{payload:{p_user_id:user.id,p_session_id:claims.session_id,p_action:action,p_payload:payload}});let data;try{data=await response.json();}catch{sqlFailure(null);}if(!response.ok)sqlFailure(data);return data;}
 const pathFor=(prefix,path)=>`/storage/v1/object/${prefix}/kiko-social/${path.split('/').map(encodeURIComponent).join('/')}`;
 let result;
 if(body.image_base64!==undefined){
 const bytes=decodeJPEG(body.image_base64),hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),b=>b.toString(16).padStart(2,'0')).join('');
 const {image_base64,...payload}=body;payload._image_hash=hash;
 const uploadKind=body.action==='avatar_update'?'avatar':body.action==='cover_update'?'cover':'message';
 const prep=await rpc(`${uploadKind}_prepare`,payload);
 if(prep.message)result=prep;
 else{
 const path=prep._upload_path;if(typeof path!=='string'||!new RegExp(`^${user.id}/${uploadKind}/${body.id}\\.jpg$`,'i').test(path))fail(503,'media_unavailable','Image is unavailable.');
 // POST never upserts. On a concurrent/lost upload reply compare actual immutable bytes.
 const uploaded=await call(`/storage/v1/object/kiko-social/${path.split('/').map(encodeURIComponent).join('/')}`,{bytes,headers:{'content-type':'image/jpeg','x-upsert':'false'}});
 if(!uploaded.ok){
 await uploaded.body?.cancel();const stored=await call(pathFor('authenticated',path),{method:'GET'});
 if(!stored.ok||!stored.body)fail(503,'media_unavailable','Image upload is unavailable.');
 const reader=stored.body.getReader(),chunks=[];let length=0;try{while(true){const {value,done}=await reader.read();if(done)break;length+=value.length;if(length>1048576)fail(503,'media_unavailable','Image is unavailable.');chunks.push(value);}}finally{await reader.cancel();}
 const existing=new Uint8Array(length);let offset=0;for(const chunk of chunks){existing.set(chunk,offset);offset+=chunk.length;}if(!constantTimeEqual(existing,bytes))fail(409,'immutable_conflict','This request cannot be changed.');
 }else await uploaded.body?.cancel();
 result=await rpc(uploadKind==='message'?'send_message':`${uploadKind}_commit`,{...payload,_media_validated:true});
 }
 }else result=await rpc(body.action,body);
 async function sign(path,bucket){try{if(typeof path!=='string'||!path.split('/').every(x=>/^[A-Za-z0-9_.-]+$/.test(x)))return null;const response=await call(`/storage/v1/object/sign/${bucket}/${path.split('/').map(encodeURIComponent).join('/')}`,{payload:{expiresIn:60}});const data=await response.json();if(!response.ok||typeof data.signedURL!=='string')return null;const url=new URL(data.signedURL.startsWith('/storage/v1/')?data.signedURL:`/storage/v1${data.signedURL}`,base);return url.origin===new URL(base).origin&&url.protocol==='https:'&&url.pathname.startsWith('/storage/v1/object/')?url.href:null;}catch{return null;}}
 async function present(value){if(Array.isArray(value))return Promise.all(value.map(present));if(!value||typeof value!=='object')return value;const out={};for(const [key,item]of Object.entries(value))if(!key.startsWith('_'))out[key]=await present(item);for(const [internal,external,bucket]of [['_avatar_path','avatar_url','kiko-social'],['_profile_cover_path','cover_url','kiko-social'],['_image_path','image_url','kiko-social'],['_cover_path','cover_url','kiko-videos'],['_video_path','video_url','kiko-videos']])if(value[internal])out[external]=await sign(value[internal],bucket);if(Array.isArray(value._image_paths))out.image_urls=await Promise.all(value._image_paths.map(path=>sign(path,'kiko-videos')));return out;}
 return reply(200,await present(result));
 }catch(error){if(error instanceof ApiError)return failure(error.status,error.code,error.message);return failure(503,'social_unavailable','Social service is unavailable. Please try again later.');}};}
if(import.meta.main)Deno.serve(createHandler());
