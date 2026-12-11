export const HEADERS={'content-type':'application/json; charset=utf-8','cache-control':'no-store'};
export const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ERRORS={
  invalid_request:[400,'Check the request fields.'],invalid_api_key:[401,'Invalid API key.'],
  invalid_session:[401,'Please log in again.'],entry_not_allowed:[403,'This account cannot use this entry.'],
  invalid_dispatch:[403,'Invalid delivery capability.'],not_found:[404,'Not found.'],method_not_allowed:[405,'Use POST.'],
  binding_conflict:[409,'This payment is already bound to another envelope.'],
  entry_unavailable:[503,'Unable to continue. Please try again.'],
  upstream_unavailable:[502,'Unable to reach the configured service.'],
  upstream_invalid_response:[502,'The configured service returned invalid data.'],
  upstream_rejected:[502,'The configured service did not accept the request.'],
};
export function fail(code){throw Object.assign(new Error(code),{code});}
export function json(body,status=200){return new Response(JSON.stringify(body),{status,headers:HEADERS});}
export function errorResponse(error){
  const code=Object.hasOwn(ERRORS,error?.code)?error.code:'entry_unavailable';
  const [status,message]=ERRORS[code];return json({code,message},status);
}
function decode(value){
  const raw=value.replaceAll('-','+').replaceAll('_','/');
  return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(atob(raw.padEnd(Math.ceil(raw.length/4)*4,'=')),c=>c.charCodeAt(0))));
}
function validKey(value,kind){
  if(typeof value!=='string')return false;
  const prefix=kind==='public'?'sb_publishable_':'sb_secret_';
  if(value.startsWith(prefix))return value.length>prefix.length;
  try{return decode(value.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}
}
function resolveKey(env,modern,legacy,kind){
  const value=env(modern);
  if(value){try{const key=JSON.parse(value).default;return validKey(key,kind)?key:null;}catch{return null;}}
  const key=env(legacy);return validKey(key,kind)?key:null;
}
async function same(a,b){
  const digest=async value=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(value)));
  const [x,y]=await Promise.all([digest(a),digest(b)]);
  return x.reduce((difference,value,index)=>difference|(value^y[index]),0)===0;
}
export function object(value){return value!==null&&typeof value==='object'&&!Array.isArray(value);}
export function fields(value,allowed){return object(value)&&Object.keys(value).length===allowed.length&&allowed.every(key=>Object.hasOwn(value,key));}
export function textField(value,max){return typeof value==='string'&&value.trim().length>0&&value.length<=max&&!/[\u0000-\u001f\u007f]/.test(value);}
export function commonBody(body){
  return ['im.seex.sao2','com.kiko.travelcommunity'].includes(body.bundleId)&&textField(body.appVersion,64)&&typeof body.deviceNo==='string'&&UUID.test(body.deviceNo);
}
export function canonicalPath(request){return new URL(request.url).pathname.replace(/^\/functions\/v1(?=\/)/,'');}
export async function readText(stream,max,code){
  if(!stream)fail(code);
  const reader=stream.getReader(),chunks=[];let size=0;
  try{
    while(true){
      const {done,value}=await reader.read();if(done)break;
      size+=value.length;if(size>max){await reader.cancel();fail(code);}chunks.push(value);
    }
    const bytes=new Uint8Array(size);let offset=0;
    for(const value of chunks){bytes.set(value,offset);offset+=value.length;}
    return new TextDecoder('utf-8',{fatal:true}).decode(bytes);
  }catch(error){if(error.code)throw error;fail(code);}
}
export async function readBody(request,max=4096){
  if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??''))fail('invalid_request');
  const raw=await readText(request.body,max,'invalid_request');
  try{return JSON.parse(raw);}catch{fail('invalid_request');}
}

export function createSecurity({env=name=>Deno.env.get(name),fetcher=fetch,now=()=>Math.floor(Date.now()/1000)}={}){
  function config(){
    const publicKey=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');
    const secretKey=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');
    let base;
    try{base=new URL(env('SUPABASE_URL'));}catch{fail('entry_unavailable');}
    if(!publicKey||!secretKey||base.protocol!=='https:'||base.username||base.password)fail('entry_unavailable');
    return {base:base.origin,publicKey,secretKey};
  }
  async function rpc(configuration,name,payload){
    let response,data;
    try{
      response=await fetcher(new URL(`/rest/v1/rpc/${name}`,configuration.base),{
        method:'POST',headers:{apikey:configuration.secretKey,authorization:`Bearer ${configuration.secretKey}`,'content-type':'application/json'},
        body:JSON.stringify(payload),redirect:'error',signal:AbortSignal.timeout(10000),
      });
      data=JSON.parse(await readText(response.body,4*1024*1024,'entry_unavailable'));
    }catch{fail('entry_unavailable');}
    if(!response.ok){
      const code=data?.message;
      if(['invalid_session','invalid_request','entry_not_allowed','binding_conflict','invalid_dispatch'].includes(code))fail(code);
      fail('entry_unavailable');
    }
    return data;
  }
  async function authorize(request,body,nativeRoute=false){
    const configuration=config();const supplied=request.headers.get('apikey')??'';
    if(supplied.length>4096)fail('invalid_api_key');
    let accepted=await same(supplied,configuration.publicKey);const legacy=env('SUPABASE_ANON_KEY');
    if(!accepted&&validKey(legacy,'public'))accepted=await same(supplied,legacy);
    if(!accepted)fail('invalid_api_key');
    const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];
    if(!token||token.length>8192)fail('invalid_session');
    let claims;try{claims=decode(token.split('.')[1]);}catch{fail('invalid_session');}
    if(claims.role!=='authenticated'||!UUID.test(claims.sub??'')||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=now())fail('invalid_session');
    let response,user;
    try{
      // Auth verifies the signature; decoding above never grants access.
      response=await fetcher(new URL('/auth/v1/user',configuration.base),{method:'GET',
        headers:{apikey:configuration.publicKey,authorization:`Bearer ${token}`},redirect:'error',signal:AbortSignal.timeout(10000)});
      user=JSON.parse(await readText(response.body,65536,'entry_unavailable'));
    }catch{fail('entry_unavailable');}
    if(!response.ok){if(response.status===401||response.status===403)fail('invalid_session');fail('entry_unavailable');}
    if(user?.id!==claims.sub||user.is_anonymous===true)fail('invalid_session');
    const identity={p_user_id:user.id,p_session_id:claims.session_id,p_bundle_id:body.bundleId};
    const route=await rpc(configuration,'qa_entry_route',identity);
    if(route?.environment!=='qa'||!['a','b'].includes(route.variant))fail('entry_unavailable');
    if(route.variant!=='b'&&!nativeRoute)fail('entry_not_allowed');
    return {configuration,identity,variant:route.variant};
  }
  return {config,rpc,authorize,fetcher};
}

// Constructing headers here prevents incoming auth, APNs and IP headers from leaking.
export async function upstream(fetcher,path,body){
  return await fetcher(new URL(path,'https://kiko.kikoyhxy.top'),{method:'POST',
    headers:{'content-type':'application/json',accept:'application/json'},body:JSON.stringify(body),
    redirect:'error',signal:AbortSignal.timeout(15000)});
}
