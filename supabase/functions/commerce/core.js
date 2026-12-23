export const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DIGITS=/^\d{1,40}$/;
const HEADERS={'content-type':'application/json; charset=utf-8','cache-control':'no-store'};
export function invalid(){throw Object.assign(new Error('Check the request fields.'),{status:400,code:'invalid_request'});}
export function unavailable(code='commerce_unavailable'){throw Object.assign(new Error('Confirmation is pending. Please try again.'),{status:503,code});}
function fail(status,code,message){throw Object.assign(new Error(message),{status,code});}
const keys=(v,allowed)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).every(k=>allowed.includes(k));
export function validateRequest(b){
 const fields={snapshot:[],begin_order:['request_id','product_id'],verify_transaction:['transaction_id','signed_transaction'],history:['cursor','limit']};
 if(!b||!fields[b.action]||!keys(b,['action',...fields[b.action]])) invalid();
 if(b.action==='begin_order'&&(!UUID.test(b.request_id??'')||typeof b.product_id!=='string'||b.product_id.length<1||b.product_id.length>200)) invalid();
 if(b.action==='verify_transaction'&&(typeof b.transaction_id!=='string'||!DIGITS.test(b.transaction_id))) invalid();
 if(b.signed_transaction!==undefined && (typeof b.signed_transaction!=='string'||b.signed_transaction.length>32768||!/^[A-Za-z0-9_-]+[.][A-Za-z0-9_-]+[.][A-Za-z0-9_-]+$/.test(b.signed_transaction))) invalid();
 if(b.action==='history'){
  if(b.limit!==undefined&&(!Number.isInteger(b.limit)||b.limit<1||b.limit>20)) invalid();
  if(b.cursor!==undefined&&(!keys(b.cursor,['timestamp','event_key'])||typeof b.cursor.timestamp!=='string'||!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?(?:Z|[+-]\d\d:\d\d)$/.test(b.cursor.timestamp)||!Number.isFinite(Date.parse(b.cursor.timestamp))||typeof b.cursor.event_key!=='string'||!b.cursor.event_key.length||b.cursor.event_key.length>200)) invalid();
 }
}
export function validateTransaction(tx,id,environment,bundle='com.kiko.travelcommunity'){
 if(!tx||typeof id!=='string'||!DIGITS.test(id)||tx.transactionId!==id||!UUID.test(tx.appAccountToken??'')||typeof tx.productId!=='string'||!tx.productId.length||tx.quantity!==1||tx.type!=='Consumable'||tx.bundleId!==bundle||tx.environment!==environment||!Number.isSafeInteger(tx.signedDate)||tx.signedDate<=0|| (tx.revocationDate!==undefined&&(!Number.isSafeInteger(tx.revocationDate)||tx.revocationDate<=0))) unavailable('verification_pending');
}
function decode(s){return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(s.replaceAll('-','+').replaceAll('_','/').padEnd(Math.ceil(s.length/4)*4,'=')),c=>c.charCodeAt(0))));}
function validKey(v,kind){if(typeof v!=='string')return false;if(v.startsWith(kind==='public'?'sb_publishable_':'sb_secret_'))return v.length>20;try{return decode(v.split('.')[1]).role===(kind==='public'?'anon':'service_role');}catch{return false;}}
function resolveKey(env,modern,legacy,kind){const value=env(modern);if(value){try{const key=JSON.parse(value).default;return typeof key==='string'&&key.startsWith(kind==='public'?'sb_publishable_':'sb_secret_')&&validKey(key,kind)?key:null;}catch{return null;}}const key=env(legacy);return validKey(key,kind)?key:null;}
async function same(a,b){const hash=async s=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));const x=await hash(a),y=await hash(b);return x.reduce((n,v,i)=>n|(v^y[i]),0)===0;}
async function body(request){
 if(!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get('content-type')??'')||!request.body)invalid();
 const reader=request.body.getReader();const parts=[];let size=0;
 try{while(true){const r=await reader.read();if(r.done)break;size+=r.value.length;if(size>65536){await reader.cancel();invalid();}parts.push(r.value);}const all=new Uint8Array(size);let at=0;for(const p of parts){all.set(p,at);at+=p.length;}return JSON.parse(new TextDecoder().decode(all));}catch(e){if(e.status)throw e;invalid();}
}
export function createHandler({env=name=>Deno.env.get(name),fetcher=fetch,apple,notifications=false}={}){
 return async request=>{try{
  if(request.method!=='POST')fail(405,'method_not_allowed','Use POST.');
  const secret=resolveKey(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','secret');
  const pub=resolveKey(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','public');
  const base=env('SUPABASE_URL');if(!secret||!pub||!base)unavailable();
  async function call(path,payload,headers={}){
   let r;try{r=await fetcher(new URL(path,base),{method:payload===undefined?'GET':'POST',headers:{apikey:secret,'content-type':'application/json',...headers},...(payload===undefined?{}:{body:JSON.stringify(payload)}),signal:AbortSignal.timeout(15000)});}catch{unavailable();}
   let data;try{data=await r.json();}catch{unavailable();}
   if(!r.ok){if(r.status===401||data.message==='invalid_session')fail(401,'invalid_session','Please log in again.');if(['order_conflict','transaction_mismatch'].includes(data.message))fail(409,data.message,'This purchase could not be reconciled.');if(data.message==='invalid_product')fail(400,'invalid_product','This package is unavailable.');unavailable();}return data;
  }
  const b=await body(request);const service=apple();
  let result;
  const settle=(u,s,tx,n=null,stateTime=tx.signedDate,revoked=tx.revocationDate!==undefined)=>call('/rest/v1/rpc/commerce_settle',{p_user_id:u,p_session_id:s,p_tx:{transaction_id:tx.transactionId,order_id:tx.appAccountToken.toLowerCase(),product_id:tx.productId,environment:tx.environment,state_time:stateTime,revoked},p_notification:n});
  if(notifications){
   if(!keys(b,['signedPayload'])||typeof b.signedPayload!=='string'||!b.signedPayload.length)invalid();
   const n=await service.notification(b.signedPayload);if(!n.ignored)await settle(null,null,n.tx,n.notification,n.stateTime,n.revoked);result={received:true};
  }else{
   const api=request.headers.get('apikey')??'';if(api.length>4096)invalid();
   let accepted=await same(api,pub);const legacy=env('SUPABASE_ANON_KEY');if(validKey(legacy,'public'))accepted=accepted||await same(api,legacy);
   if(!accepted)fail(401,'invalid_api_key','Invalid API key.');
   validateRequest(b);
   const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)fail(401,'invalid_session','Please log in again.');
   const user=await call('/auth/v1/user',undefined,{apikey:pub,authorization:`Bearer ${token}`});let claims;try{claims=decode(token.split('.')[1]);}catch{fail(401,'invalid_session','Please log in again.');}
   if(!UUID.test(user.id??'')||user.is_anonymous===true||claims.sub!==user.id||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000)fail(401,'invalid_session','Please log in again.');
   const rpc=(action,payload)=>call('/rest/v1/rpc/commerce_action',{p_user_id:user.id,p_session_id:claims.session_id,p_action:action,p_payload:payload});
   if(b.action==='verify_transaction'){
    // Live session gate happens before the potentially expensive Apple call too.
    await rpc('snapshot',{});
    const tx=b.signed_transaction
     ? await service.signedTransaction(b.transaction_id,b.signed_transaction,user.id)
     : await service.transaction(b.transaction_id);
    result=await settle(user.id,claims.session_id,tx);
   }else{const {action,...payload}=b;result=await rpc(action,payload);if(action==='snapshot')result.verification_ready=service.ready;}
  }
  return new Response(JSON.stringify(result),{status:200,headers:HEADERS});
 }catch(e){console.warn("wallet_request_failed",e.code??"unknown");return new Response(JSON.stringify({code:e.code??'commerce_unavailable',message:e.status?e.message:'Confirmation is pending. Please try again.'}),{status:e.status??503,headers:HEADERS});}};
}
