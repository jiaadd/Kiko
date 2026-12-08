// SDK-free bounded transport. No secrets, upstream bodies, manifests or leases logged.
export const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$(?![\s\S])/i;
export const ERRORS={method_not_allowed:[405,'Use POST.'],invalid_api_key:[401,'Invalid API key.'],invalid_session:[401,'Please log in again.'],invalid_request:[400,'Check the request fields.'],registration_conflict:[409,'This registration changed. Please try again.'],unavailable:[404,'This notification is no longer available.'],push_unavailable:[503,'Notifications are currently unavailable. Please try again later.'],invalid_wake:[403,'Invalid worker capability.']};
export function fail(code='push_unavailable'){throw Object.assign(new Error(code),{code});}
export function reply(status,value){return new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json; charset=utf-8','cache-control':'no-store'}});}
export function failure(e,worker=false){const code=worker&&e?.code==='invalid_wake'?'invalid_wake':Object.hasOwn(ERRORS,e?.code)?e.code:'push_unavailable';const [s,m]=ERRORS[code];return reply(s,{code,message:m});}
export const keys=(o,allowed)=>o&&typeof o==='object'&&!Array.isArray(o)&&Object.keys(o).every(k=>allowed.includes(k));
export function decode(s){return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(s.replaceAll('-','+').replaceAll('_','/').padEnd(Math.ceil(s.length/4)*4,'=')),c=>c.charCodeAt(0))));}
function validKey(v,kind){if(typeof v!=='string')return false;if(v.startsWith(kind==='public'?'sb_publishable_':'sb_secret_'))return v.length>20;try{return decode(v.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}}
export function resolveKey(env,modern,legacy,kind){const value=env(modern);if(value){try{const key=JSON.parse(value).default;return typeof key==='string'&&key.startsWith(kind==='public'?'sb_publishable_':'sb_secret_')&&validKey(key,kind)?key:null;}catch{return null;}}const key=env(legacy);return validKey(key,kind)?key:null;}
export function config(env,worker=false){const secret=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');const pub=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');const base=env('SUPABASE_URL');if(!secret||!base||(!worker&&!pub))fail();return {secret,pub,base};}
export async function checkKey(request,env,pub){const v=request.headers.get('apikey')??'';if(v.length>4096)fail('invalid_api_key');const hash=async s=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));const actual=await hash(v);let accepted=0;for(const k of [pub,env('SUPABASE_ANON_KEY')].filter(k=>validKey(k,'public'))){const expected=await hash(k);accepted|=Number(actual.reduce((a,b,i)=>a|(b^expected[i]),0)===0);}if(!accepted)fail('invalid_api_key');}
export async function readBody(request,limit=4096,code='invalid_request',deadline=Date.now()+10000,now=Date.now){
 if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??'')||!request.body)fail(code);
 const length=request.headers.get('content-length');if(length!==null&&(!/^\d+$/.test(length)||Number(length)>limit))fail(code);
 const reader=request.body.getReader(),parts=[];let size=0;
 try{while(true){const remaining=deadline-now();if(remaining<=0)fail(code);let timer;const r=await Promise.race([reader.read(),new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error('deadline')),remaining);})]).finally(()=>clearTimeout(timer));if(r.done)break;size+=r.value.length;if(size>limit)fail(code);parts.push(r.value);}const all=new Uint8Array(size);let at=0;for(const p of parts){all.set(p,at);at+=p.length;}return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(all));}catch{void reader.cancel().catch(()=>{});fail(code);}
}
export function transport({fetcher,base,secret,pub,deadline=()=>Date.now()+10000,now=Date.now}){
 async function call(path,payload,{auth,method,timeout=10000}={}){
  const remaining=Math.min(timeout,deadline()-now());if(remaining<=0)fail();
  const callEnd = now() + remaining;
  let r, data;
  try {
   const abort = AbortSignal.timeout(Math.max(1, Math.floor(remaining)));
   r = await fetcher(new URL(path, base), {
    method: method ?? (auth ? 'GET' : 'POST'),
    redirect: 'error',
    headers: {
     apikey: auth ? pub : secret,
     ...(auth ? {authorization: `Bearer ${auth}`} : {}),
     'content-type': 'application/json'
    },
    ...(payload === undefined ? {} : {body: JSON.stringify(payload)}),
    signal: abort
   });
   data = r.status === 204 ? null : await readBody(r, 131072, 'push_unavailable', callEnd, now);
  } catch {
   fail();
  }
  if (!r.ok) {
   if (auth) fail('invalid_session');
   if (data?.message === 'invalid_wake') fail('invalid_wake');
   if (['invalid_session', 'invalid_request', 'registration_conflict', 'unavailable', 'push_unavailable'].includes(data?.message)) fail(data.message);
   fail();
  }
  return data;
 }
 return {call,rpc:(name,payload)=>call(`/rest/v1/rpc/${name}`,payload)};
}
