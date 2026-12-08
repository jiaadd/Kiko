export const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const HEADERS={'content-type':'application/json; charset=utf-8','cache-control':'no-store'};
const ERRORS={invalid_request:[400,'Check the request fields.'],invalid_api_key:[401,'Invalid API key.'],invalid_session:[401,'Please log in again.'],not_found:[404,'This report is unavailable.'],support_unavailable:[503,'Support is currently unavailable. Please try again.'],method_not_allowed:[405,'Use POST.']};
function fail(code){const [status,message]=ERRORS[code]??ERRORS.support_unavailable;throw Object.assign(new Error(message),{status,code:ERRORS[code]?code:'support_unavailable'});}
const keys=(o,allowed)=>o&&typeof o==='object'&&!Array.isArray(o)&&Object.keys(o).every(k=>allowed.includes(k));
const uuid=v=>typeof v==='string'&&UUID.test(v);
export function validateRequest(b){
 const fields={bootstrap:[],reports:['cursor','limit'],report:['id','source']};
 if(!b||!Object.hasOwn(fields,b.action)||!keys(b,['action',...fields[b.action]]))fail('invalid_request');
 if(b.action==='report'&&(!uuid(b.id)||!['video','social'].includes(b.source)))fail('invalid_request');
 if(b.limit!==undefined&&(!Number.isInteger(b.limit)||b.limit<1||b.limit>20))fail('invalid_request');
 if(b.cursor!==undefined&&(!keys(b.cursor,['timestamp','id','source'])||!uuid(b.cursor.id)||!['video','social'].includes(b.cursor.source)||typeof b.cursor.timestamp!=='string'||!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?(?:Z|[+-]\d\d:\d\d)$/.test(b.cursor.timestamp)||!Number.isFinite(Date.parse(b.cursor.timestamp))))fail('invalid_request');
}
function decode(s){return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(s.replaceAll('-','+').replaceAll('_','/').padEnd(Math.ceil(s.length/4)*4,'=')),c=>c.charCodeAt(0))));}
function validKey(v,kind){if(typeof v!=='string')return false;if(v.startsWith(kind==='public'?'sb_publishable_':'sb_secret_'))return v.length>20;try{return decode(v.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}}
function resolveKey(env,modern,legacy,kind){const value=env(modern);if(value){try{const key=JSON.parse(value).default;return typeof key==='string'&&key.startsWith(kind==='public'?'sb_publishable_':'sb_secret_')&&validKey(key,kind)?key:null;}catch{return null;}}const key=env(legacy);return validKey(key,kind)?key:null;}
async function same(a,b){const hash=async s=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));const x=await hash(a),y=await hash(b);return x.reduce((n,v,i)=>n|(v^y[i]),0)===0;}
async function body(request){
 if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??'')||!request.body)fail('invalid_request');
 const reader=request.body.getReader();const chunks=[];let size=0;
 try{while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>32768){await reader.cancel();fail('invalid_request');}chunks.push(value);}const bytes=new Uint8Array(size);let at=0;for(const p of chunks){bytes.set(p,at);at+=p.length;}return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));}catch(e){if(e.status)throw e;fail('invalid_request');}
}
export function createHandler({env=n=>Deno.env.get(n),fetcher=fetch}={}){
 return async request=>{try{
  if(request.method!=='POST')fail('method_not_allowed');
  const secret=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');const pub=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');const base=env('SUPABASE_URL');
  if(!secret||!pub||!base)fail('support_unavailable');
  const api=request.headers.get('apikey')??'';if(api.length>4096)fail('invalid_api_key');
  let accepted=await same(api,pub);const legacy=env('SUPABASE_ANON_KEY');if(validKey(legacy,'public'))accepted=accepted||await same(api,legacy);if(!accepted)fail('invalid_api_key');
  const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)fail('invalid_session');
  async function call(path,payload,auth=false){
   let r,data;try{r=await fetcher(new URL(path,base),{method:auth?'GET':'POST',headers:{apikey:auth?pub:secret,'content-type':'application/json',...(auth?{authorization:`Bearer ${token}`}:{})},...(auth?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(15000)});data=await r.json();}catch{fail('support_unavailable');}
   if(!r.ok){if(auth||r.status===401)fail('invalid_session');fail(Object.hasOwn(ERRORS,data?.message)?data.message:'support_unavailable');}return data;
  }
  // The auth service verifies signature/revocation; decoded claims only bind its user.
  const user=await call('/auth/v1/user',undefined,true);let claims;try{claims=decode(token.split('.')[1]);}catch{fail('invalid_session');}
  if(!uuid(user.id)||user.is_anonymous===true||claims.sub!==user.id||claims.role!=='authenticated'||!uuid(claims.session_id)||!Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000)fail('invalid_session');
  const b=await body(request);validateRequest(b);const {action,...payload}=b;
  const result=await call('/rest/v1/rpc/support_action',{p_user_id:user.id,p_session_id:claims.session_id,p_action:action,p_payload:payload});
  return new Response(JSON.stringify(result),{status:200,headers:HEADERS});
 }catch(e){const code=Object.hasOwn(ERRORS,e?.code)?e.code:'support_unavailable';const [status,message]=ERRORS[code];return new Response(JSON.stringify({code,message}),{status,headers:HEADERS});}};
}
