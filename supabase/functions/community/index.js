const encoder = new TextEncoder();
const decoder = new TextDecoder();
const MAX_BODY = 32 * 1024;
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


const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ACTIONS = {
 climb_catalog:[],climb_feed:['source','topic_id','author_id','following','cursor','limit'],climb_summary:['author_id'],climb_profile:['age'],
 climb_progress_start:['lesson_id','session_id'],climb_progress:['lesson_id','session_id','position'],
 feed: ['query','country_code','destination_id','following','cursor','limit'],
 detail:['id'],destinations:[],like:['id','value'],save:['id','value'],follow:['author_id','value'],block:['author_id','value'],
 comments:['id','cursor','limit'],create_comment:['id','comment_id','body'],delete_comment:['comment_id'],
 report:['id','reason','details','report_id'],report_comment:['comment_id','report_id','reason','details'],mine:['cursor','limit'],saved:['cursor','limit'],
 edit_caption:['id','caption'],delete_video:['id'],wallet:[],checkin:[],
 prepare_upload:['id','caption','destination_id','topic_id','media_type','images','duration_seconds','width','height','video_bytes','cover_bytes'],submit:['id'],
};
const REASONS=['spam','nudity','violence','harassment','misinformation','other'];
class ApiError extends Error {
 constructor(status,code,message) { super(message);this.status=status;this.code=code; }
}
const fail = (status,code,message) => {throw new ApiError(status,code,message);};
function invalid() {fail(400,'invalid_input','Check the request fields.');}
export function validateBody(body) {
 const allowed=typeof body.action==='string'&&Object.hasOwn(ACTIONS,body.action)?ACTIONS[body.action]:null;
 if (!allowed) fail(400,'invalid_action','Unknown community action.');
 if (Object.keys(body).some(k=>k!=='action'&&!allowed.includes(k))) invalid();
 for (const field of ['id','author_id','comment_id','report_id']) {
  if (allowed.includes(field) && !(field==='author_id'&&body.action.startsWith('climb_')&&body[field]===undefined) && !UUID.test(body[field]??'')) invalid();
 }
 for (const [key,max] of [['caption',500],['body',500],['query',100],['details',1000],['destination_id',64]]) {
  if (body[key]!==undefined && body[key]!==null && (typeof body[key]!=='string'||Array.from(body[key]).length>max)) invalid();
 }
 if (['prepare_upload','edit_caption'].includes(body.action)&&typeof body.caption!=='string') invalid();
 if(body.action==='create_comment'&&(typeof body.body!=='string'||!body.body.trim())) invalid();
 if(allowed.includes('value')&&typeof body.value!=='boolean') invalid();
 if(body.following!==undefined&&typeof body.following!=='boolean') invalid();
 if(body.topic_id!==undefined&&body.topic_id!==null&&(typeof body.topic_id!=='string'||!(/^[a-z][a-z0-9-]{0,47}$/).test(body.topic_id))) invalid();
 if(body.action==='climb_feed'&&!['feed','mine','saved'].includes(body.source)) invalid();
 if(body.action==='climb_profile'&&body.age!==null&&(!Number.isInteger(body.age)||body.age<13||body.age>120)) invalid();
 if(['climb_progress_start','climb_progress'].includes(body.action)&&(!(/^[a-z][a-z0-9-]{0,47}$/).test(body.lesson_id??'')||!UUID.test(body.session_id??''))) invalid();
 if(body.action==='climb_progress'&&(!Number.isInteger(body.position)||body.position<0||body.position>14400)) invalid();
 if(body.country_code!==undefined&&(typeof body.country_code!=='string'|| !/^(?:[A-Z]{2})?$/.test(body.country_code))) invalid();
 if(body.limit!==undefined&&(!Number.isInteger(body.limit)||body.limit<1||body.limit>20)) invalid();
 if(body.cursor!==undefined&&body.cursor!==null) {
  if(typeof body.cursor!=='object'||Array.isArray(body.cursor)||Object.keys(body.cursor).some(k=>!['timestamp','id'].includes(k))||!UUID.test(body.cursor.id??'')||typeof body.cursor.timestamp!=='string'||body.cursor.timestamp.length>40||!Number.isFinite(Date.parse(body.cursor.timestamp))) invalid();
 }
 if(['report','report_comment'].includes(body.action)&&!REASONS.includes(body.reason)) invalid();
 if(body.action==='prepare_upload') {
  if(body.media_type!==undefined&&!['video','image'].includes(body.media_type)) invalid();
  if(body.media_type==='image') {
   if(['duration_seconds','width','height','video_bytes','cover_bytes'].some(key=>Object.hasOwn(body,key))||!Array.isArray(body.images)||body.images.length<1||body.images.length>9) invalid();
   for(const image of body.images) {
    if(image===null||typeof image!=='object'||Array.isArray(image)||Object.keys(image).some(key=>!['bytes','width','height'].includes(key))) invalid();
    for(const [key,max] of [['bytes',8*1024*1024],['width',8192],['height',8192]]) if(!Number.isInteger(image[key])||image[key]<1||image[key]>max) invalid();
   }
  } else {
   if(Object.hasOwn(body,'images')||!Number.isFinite(body.duration_seconds)||body.duration_seconds<1||body.duration_seconds>60) invalid();
   for(const [key,max] of [['width',8192],['height',8192],['video_bytes',30*1024*1024],['cover_bytes',2*1024*1024]]) if(!Number.isInteger(body[key])||body[key]<1||body[key]>max) invalid();
  }
 }
 return body;
}
function sqlFailure(data) {
 const names={invalid_session:[401,'Please log in again.'],forbidden:[403,'This action is unavailable.'],video_unavailable:[404,'This post is unavailable.'],comment_unavailable:[404,'This comment is unavailable.'],report_conflict:[409,'This report cannot be changed.'],content_not_allowed:[400,'This text is not allowed. Please edit it and try again.'],invalid_input:[400,'Check the request fields.'],invalid_action:[400,'Unknown community action.'],upload_conflict:[409,'This upload cannot be changed.'],upload_incomplete:[400,'Upload all files before submitting.'],insufficient_balance:[402,'You need 99 Coins to submit a post.'],rate_limited:[429,'Too many requests. Please try again later.']};
 const code=Object.hasOwn(names,data?.message)?data.message:null;
 if(code) fail(names[code][0],code,names[code][1]);
 if(['22P02','22007','22008','22003','23502','23503','23505','23514'].includes(data?.code)) invalid();
 fail(503,'community_unavailable','Community service is unavailable. Please try again later.');
}
function storageURL(base,path) {
 if(typeof path!=='string') fail(503,'media_unavailable','Media is temporarily unavailable.');
 const result=new URL(path.startsWith('/storage/v1/')?path:`/storage/v1${path.startsWith('/')?'':'/'}${path}`,base);
 if(result.origin!==new URL(base).origin||!result.pathname.startsWith('/storage/v1/object/')) fail(503,'media_unavailable','Media is temporarily unavailable.');
 return result.href;
}
export function validMagic(bytes,mime) {
 return mime==='video/mp4'? bytes.length>=12 && String.fromCharCode(...bytes.slice(4,8))==='ftyp':bytes.length>=3&&bytes[0]===255&&bytes[1]===216&&bytes[2]===255;
}
export function createHandler({env=(name)=>Deno.env.get(name),fetcher=fetch}={}) {
 return async request=>{
  try {
   if(request.method==='OPTIONS') return new Response(null,{status:204});
   if(request.method!=='POST') return failure(405,'method_not_allowed','Use POST.');
   const publicKey=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');
   const serviceKey=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');
   const base=env('SUPABASE_URL');
   if(!publicKey||!serviceKey||!base) fail(503,'community_unavailable','Community service is unavailable.');
   const supplied=request.headers.get('apikey')??'';
   if(supplied.length>4096) fail(401,'invalid_api_key','Invalid API key.');
   const body=await readBody(request);
   if(!body) fail(400,'invalid_request','Send a JSON object no larger than 32 KiB.');
   const constantMatch=async(a,b)=>constantTimeEqual(await digest(a),await digest(b));
   async function call(path,{method='POST',payload,headers={}}={}) {
    let response;
    try {response=await fetcher(new URL(path,base),{method,headers:{apikey:serviceKey,...(payload===undefined?{}:{'content-type':'application/json'}),...headers},...(payload===undefined?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(15000)});}
    catch {fail(503,'community_unavailable','Community service is unavailable.');}
    return response;
   }
   async function jsonCall(path,payload) {
    const response=await call(path,{payload});let data;try{data=await response.json();}catch{sqlFailure(null);}
    if(!response.ok) sqlFailure(data);return data;
   }
   if(body.action==='moderate') {
    if(!await constantMatch(supplied,serviceKey)) fail(403,'forbidden','This action is unavailable.');
    if(Object.keys(body).some(k=>!['action','id','decision','reason'].includes(k))||!UUID.test(body.id??'')||!['approve','reject','remove'].includes(body.decision)||(body.reason!==undefined&&(typeof body.reason!=='string'||Array.from(body.reason).length>200))) invalid();
    return reply(200,await jsonCall('/rest/v1/rpc/community_moderate',{p_id:body.id,p_decision:body.decision,p_reason:body.reason??null}));
   }
   let accepted=Number(await constantMatch(supplied,publicKey));
   const legacy=env('SUPABASE_ANON_KEY');if(validKey(legacy,'public')) accepted|=Number(await constantMatch(supplied,legacy));
   if(!accepted) fail(401,'invalid_api_key','Invalid API key.');
   validateBody(body);
   const authorization=request.headers.get('authorization')??'';
   const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(authorization)?.[1];
   if(!token||token.length>8192) fail(401,'invalid_session','Please log in again.');
   const auth=await call('/auth/v1/user',{method:'GET',headers:{apikey:publicKey,authorization:`Bearer ${token}`}});
   let user;try{user=await auth.json();}catch{fail(503,'auth_unavailable','Account service is unavailable.');}
   if(!auth.ok){
    const code=symbolicUpstreamCode(user);
    if(auth.status===429) fail(429,'rate_limited','Too many requests. Please try again later.');
    if(code==='user_banned') fail(403,'account_disabled','This account is unavailable.');
    if(auth.status>=500) fail(503,'auth_unavailable','Account service is unavailable.');
    fail(401,'invalid_session','Please log in again.');
   }
   let claims;try{claims=JSON.parse(decoder.decode(base64UrlToBytes(token.split('.')[1])));}catch{fail(401,'invalid_session','Please log in again.');}
   if(!UUID.test(user?.id??'')||claims.sub!==user.id||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000) fail(401,'invalid_session','Please log in again.');
   const rpc=async(action,payload)=>jsonCall('/rest/v1/rpc/community_action',{p_user_id:user.id,p_session_id:claims.session_id,p_action:action,p_payload:payload});
   const pathFor=path=>`/storage/v1/object/${path.split('/').map(encodeURIComponent).join('/')}`;
   async function legacyObjectMissing(path) {
    // Some hosted Storage versions wrap NoSuchKey in HTTP400. HEAD has no
    // error body: only the same authenticated object's bounded info can prove it.
    try {
     const info=await call(pathFor(`info/authenticated/kiko-videos/${path}`),{method:'GET'});
     const length=info.headers.get('content-length');
     if(![400,404].includes(info.status)||!/^application\/json(?:\s*;|\s*$)/i.test(info.headers.get('content-type')??'')||
        (length!==null&&(!/^\d+$/.test(length)||Number(length)>4096))||!info.body) {
      await info.body?.cancel();return false;
     }
     const reader=info.body.getReader(),bytes=new Uint8Array(4096);let count=0;
     try {
      while(true) {
       const {value,done}=await reader.read();if(done)break;
       if(count+value.length>bytes.length)return false;
       bytes.set(value,count);count+=value.length;
      }
     } finally {await reader.cancel();}
     const error=JSON.parse(decoder.decode(bytes.subarray(0,count)));
     return error?.statusCode==='404'&&error?.error==='not_found'&&error?.code==='NoSuchKey';
    } catch {return false;}
   }
   async function validateObject(path,size,mime,{allowMissing=false}={}) {
    const head=await call(pathFor(`authenticated/kiko-videos/${path}`),{method:'HEAD'});
    const missing=head.status===404||(head.status===400&&await legacyObjectMissing(path));
    if(missing&&allowMissing) return false;
    if(!head.ok&&!missing) fail(503,'media_unavailable','Media is temporarily unavailable.');
    if(!head.ok||Number(head.headers.get('content-length'))!==size||head.headers.get('content-type')?.split(';')[0]!==mime) fail(400,'upload_incomplete','The uploaded files do not match this post.');
    const response=await call(pathFor(`authenticated/kiko-videos/${path}`),{method:'GET',headers:{Range:'bytes=0-15'}});
    if(!response.ok||!response.body) fail(400,'upload_incomplete','The uploaded files are unavailable.');
    const reader=response.body.getReader();const prefix=new Uint8Array(16);let count=0;
    try {while(count<16){const {value,done}=await reader.read();if(done)break;const take=Math.min(value.length,16-count);prefix.set(value.subarray(0,take),count);count+=take;}}finally{await reader.cancel();}
    if(!validMagic(prefix.subarray(0,count),mime)) fail(400,'invalid_media','Upload valid MP4 video or JPEG image files.');
    return true;
   }
   if(body.action==='submit') {
    const manifest=await rpc('upload_manifest',{id:body.id});
    if(manifest.status==='draft') {
     if(manifest.media_type==='image') {
      if(!Array.isArray(manifest._upload?.images)||manifest._upload.images.length<1||manifest._upload.images.length>9) fail(503,'media_unavailable','Media is temporarily unavailable.');
      for(const image of manifest._upload.images) await validateObject(image.path,image.bytes,'image/jpeg');
     } else {
      await validateObject(manifest._upload.video_path,manifest._upload.video_bytes,'video/mp4');
      await validateObject(manifest._upload.cover_path,manifest._upload.cover_bytes,'image/jpeg');
     }
    }
    body._media_validated=true;
   }
   const result=await rpc(body.action,body);
   if(body.action==='prepare_upload') {
    async function upload(path,size,mime) {
     if(await validateObject(path,size,mime,{allowMissing:true})) return null;
     const response=await call(pathFor(`upload/sign/kiko-videos/${path}`),{payload:{},headers:{'x-upsert':'false'}});
     let data;try{data=await response.json();}catch{fail(503,'upload_unavailable','Upload authorization is unavailable.');}
     if(!response.ok) {
      // A retained token may complete between the HEAD and signer permission probe.
      if(await validateObject(path,size,mime,{allowMissing:true})) return null;
      fail(503,'upload_unavailable','Upload authorization is unavailable.');
     }
     return {url:storageURL(base,data.url),method:'PUT',headers:{'content-type':mime,'x-upsert':'false'}};
    }
    if(result.media_type==='image') {
     if(!Array.isArray(result._upload?.images)||result._upload.images.length<1||result._upload.images.length>9) fail(503,'media_unavailable','Media is temporarily unavailable.');
     const imageUploads=[];
     for(const image of result._upload.images) imageUploads.push(await upload(image.path,image.bytes,'image/jpeg'));
     return reply(200,{id:result.id,media_type:'image',image_uploads:imageUploads,image_uploaded:imageUploads.map(target=>target===null)});
    }
    const videoUpload=await upload(result._upload.video_path,result._upload.video_bytes,'video/mp4');
    const coverUpload=await upload(result._upload.cover_path,result._upload.cover_bytes,'image/jpeg');
    return reply(200,{id:result.id,video_upload:videoUpload,cover_upload:coverUpload,video_uploaded:videoUpload===null,cover_uploaded:coverUpload===null});
   }
   if(result._cleanup) {
    // Storage metadata is never deleted with SQL. Cleanup failure does not restore visibility.
    try {const response=await call('/storage/v1/object/kiko-videos',{method:'DELETE',payload:{prefixes:result._cleanup}});await response.body?.cancel();}catch {/* Private orphans require later GC. */}
   }
   const readSignatures=new Map();
   async function signRead(path,bucket='kiko-videos') {
    const key=`${bucket}/${path}`;
    if(!readSignatures.has(key)) readSignatures.set(key,(async()=>{
     try {
      const response=await call(pathFor(`sign/${bucket}/${path}`),{payload:{expiresIn:60}});
      const data=await response.json();return response.ok?storageURL(base,data.signedURL):null;
     }catch {return null;}
    })());
    return readSignatures.get(key);
   }
   async function present(value) {
    if(Array.isArray(value)) return Promise.all(value.map(present));
    if(value===null||typeof value!=='object') return value;
    // Check before recursing: even accidental nested metadata must not trigger signing.
    if(value.available===false) return {id:value.id,available:false};
    const out={};
    for(const [key,item] of Object.entries(value)) if(!key.startsWith('_')) out[key]=await present(item);
    for(const [internal,external] of [['_cover_path','cover_url'],['_video_path','video_url']]) if(value[internal]) {
     out[external]=await signRead(value[internal]);
    }
    if(Array.isArray(value._image_paths)) out.image_urls=await Promise.all(value._image_paths.map(path=>typeof path==='string'?signRead(path):null));
    if(value._avatar_path) out.avatar_url=await signRead(value._avatar_path,'kiko-social');
    return out;
   }
   return reply(200,await present(result));
  }catch(error){
   if(error instanceof ApiError) return failure(error.status,error.code,error.message);
   return failure(503,'community_unavailable','Community service is unavailable. Please try again later.');
  }
 };
}
if(import.meta.main) Deno.serve(createHandler());
