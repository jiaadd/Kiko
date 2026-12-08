// SOURCE ONLY — UNEXECUTED. Anonymous negative probe. No registration, valid
// capability, push_tick, provider, secrets, authenticated identity or queue reads.
// Operator supplies public URL/key explicitly; never paste service credentials.
const base=process.env.KIKO_PUBLIC_URL,publicKey=process.env.KIKO_PUBLIC_ANON_KEY;
if(!base||!publicKey)throw new Error('Provide the public project URL and public anonymous key.');
const url=new URL(base);if(url.protocol!=='https:'||!url.hostname.endsWith('.supabase.co'))throw new Error('Expected a hosted HTTPS Supabase URL.');
const assert=(v,m)=>{if(!v)throw new Error(m);};
async function probe(path,{method='POST',body='{}',key=true,bearer}={},expected,code){
 const r=await fetch(new URL(path,base),{method,headers:{'content-type':'application/json',...(key?{apikey:publicKey}:{}),...(bearer?{authorization:`Bearer ${bearer}`}:{})},...(method==='GET'?{}:{body}),signal:AbortSignal.timeout(10000)});
 const b=await r.json();assert(r.status===expected,`Unexpected status at ${path}`);if(code)assert(b.code===code||b.code==='42501',`Unexpected denial at ${path}`);
 // No response bodies/header/key/token/capability logging.
 console.log(`${path}: ${r.status}`);return b;
}
await probe('/functions/v1/push',{method:'GET',key:false},405,'method_not_allowed');
await probe('/functions/v1/push',{key:false,body:'malformed'},401,'invalid_api_key');
await probe('/functions/v1/push',{body:'malformed'},401,'invalid_session');
await probe('/functions/v1/push',{body:JSON.stringify({action:'status',environment:'sandbox',owner_id:'11111111-1111-4111-8111-111111111111'})},401,'invalid_session');
await probe('/functions/v1/push-detach',{key:false,body:JSON.stringify({detach_token:'malformed'})},400,'invalid_request');
await probe('/functions/v1/push-worker',{key:false,body:JSON.stringify({token:'malformed'})},403,'invalid_wake');
// Deliberately known bogus value, never generated/selected from any real wake.
await probe('/functions/v1/push-worker',{key:false,body:JSON.stringify({token:'0'.repeat(64)})},403,'invalid_wake');
const rpcBodies={push_action:{p_user_id:null,p_session_id:null,p_action:'status',p_payload:{environment:'sandbox'}},push_detach:{p_token:''},push_claim:{p_token:''},push_step:{p_batch_id:null,p_lease_token:null,p_action:'manifest',p_payload:{}},push_configure:{p_enabled:false}};
for(const [name,payload] of Object.entries(rpcBodies)){
 const r=await fetch(new URL(`/rest/v1/rpc/${name}`,base),{method:'POST',headers:{apikey:publicKey,authorization:`Bearer ${publicKey}`,'content-type':'application/json'},body:JSON.stringify(payload),signal:AbortSignal.timeout(10000)});
 const b=await r.json();assert([401,403].includes(r.status)&&b.code==='42501',`RPC ACL denial missing: ${name}`);console.log(`${name}: 42501`);
}
