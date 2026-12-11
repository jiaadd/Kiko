const HEADERS = {'content-type':'application/json; charset=utf-8','cache-control':'no-store'};
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const BUNDLE = new Set(['im.seex.sao2','com.kiko.travelcommunity']);
const ERRORS = {
  invalid_request:[400,'Check the request fields.'],
  invalid_api_key:[401,'Invalid API key.'],
  invalid_session:[401,'Please log in again.'],
  method_not_allowed:[405,'Use POST.'],
  qa_routing_unavailable:[503,'Unable to continue. Please try again.'],
};

function fail(code) { throw Object.assign(new Error(code),{code}); }
function decode(value) {
  const raw=value.replaceAll('-','+').replaceAll('_','/');
  return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(atob(raw.padEnd(Math.ceil(raw.length/4)*4,'=')),c=>c.charCodeAt(0))));
}
function validKey(value,kind) {
  if(typeof value!=='string') return false;
  const prefix=kind==='public'?'sb_publishable_':'sb_secret_';
  if(value.startsWith(prefix)) return value.length>prefix.length;
  try {return decode(value.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}
}
function resolveKey(env,modern,legacy,kind) {
  const value=env(modern);
  if(value) {
    try {const key=JSON.parse(value).default;return validKey(key,kind)?key:null;}catch{return null;}
  }
  const key=env(legacy); return validKey(key,kind)?key:null;
}
async function same(a,b) {
  const digest=async value=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(value)));
  const [x,y]=await Promise.all([digest(a),digest(b)]);
  return x.reduce((difference,value,index)=>difference|(value^y[index]),0)===0;
}
async function readBody(request) {
  if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??'')||!request.body) fail('invalid_request');
  const reader=request.body.getReader(); const chunks=[];let size=0;
  try {
    while(true) {
      const {done,value}=await reader.read();if(done)break;
      size+=value.length;if(size>4096){await reader.cancel();fail('invalid_request');}chunks.push(value);
    }
    const bytes=new Uint8Array(size);let offset=0;
    for(const value of chunks){bytes.set(value,offset);offset+=value.length;}
    const body=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));
    if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).length!==1||!BUNDLE.has(body.bundleId)) fail('invalid_request');
    return body;
  } catch(error) {if(error.code)throw error;fail('invalid_request');}
}

export function createHandler({env=name=>Deno.env.get(name),fetcher=fetch,now=()=>Math.floor(Date.now()/1000)}={}) {
  return async request=>{
    try {
      if(request.method!=='POST')fail('method_not_allowed');
      const publicKey=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');
      const secretKey=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');
      const base=env('SUPABASE_URL');
      if(!publicKey||!secretKey||!base)fail('qa_routing_unavailable');
      const suppliedKey=request.headers.get('apikey')??'';
      if(suppliedKey.length>4096)fail('invalid_api_key');
      let accepted=await same(suppliedKey,publicKey);
      const legacy=env('SUPABASE_ANON_KEY');
      if(!accepted&&validKey(legacy,'public'))accepted=await same(suppliedKey,legacy);
      if(!accepted)fail('invalid_api_key');
      const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];
      if(!token||token.length>8192)fail('invalid_session');
      let claims;
      try{claims=decode(token.split('.')[1]);}catch{fail('invalid_session');}
      if(claims.role!=='authenticated'||!UUID.test(claims.sub??'')||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=now())fail('invalid_session');
      const body=await readBody(request);
      async function call(path,auth,payload) {
        let response,data;
        try {
          response=await fetcher(new URL(path,base),{
            method:auth?'GET':'POST',
            headers:{apikey:auth?publicKey:secretKey,authorization:`Bearer ${auth?token:secretKey}`,'content-type':'application/json'},
            ...(auth?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(10000),
          });
          data=await response.json();
        } catch{fail('qa_routing_unavailable');}
        if(!response.ok) {
          if(response.status===401||response.status===403||data?.message==='invalid_session')fail('invalid_session');
          if(data?.message==='invalid_request')fail('invalid_request');
          fail('qa_routing_unavailable');
        }
        return data;
      }
      // Signature verification stays with Auth; the RPC additionally checks a live session.
      const user=await call('/auth/v1/user',true);
      if(user?.id!==claims.sub||user.is_anonymous===true)fail('invalid_session');
      const result=await call('/rest/v1/rpc/qa_entry_route',false,{
        p_user_id:user.id,p_session_id:claims.session_id,p_bundle_id:body.bundleId,
      });
      if(result?.environment!=='qa'||!['a','b'].includes(result.variant))fail('qa_routing_unavailable');
      return new Response(JSON.stringify({environment:'qa',variant:result.variant}),{status:200,headers:HEADERS});
    } catch(error) {
      const code=Object.hasOwn(ERRORS,error?.code)?error.code:'qa_routing_unavailable';
      const [status,message]=ERRORS[code];
      return new Response(JSON.stringify({code,message}),{status,headers:HEADERS});
    }
  };
}
