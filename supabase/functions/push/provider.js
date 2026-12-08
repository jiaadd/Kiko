// Fixed-host HTTP/2 APNs adapter. No imports/clients/key operations at module load.
import {UUID} from './transport.js';
const TOKEN=/^([0-9a-f]{2}){1,1024}$(?![\s\S])/;
export function providerConfigured(env,hasHttp2=typeof globalThis.Deno?.createHttpClient==='function'){
 return hasHttp2&&/^[A-Z0-9]{10}$(?![\s\S])/.test(env('APNS_TEAM_ID')??'')&&/^[A-Z0-9]{10}$(?![\s\S])/.test(env('APNS_KEY_ID')??'')&&/^-----BEGIN PRIVATE KEY-----\r?\n[A-Za-z0-9+/=\r\n]{80,8000}\r?\n-----END PRIVATE KEY-----\s*$/.test(env('APNS_PRIVATE_KEY')??'');
}
export const notificationPayload=event_id=>({aps:{alert:{title:'Kiko',body:'You have a new notification.'},sound:'default'},event_id});
export function classifyResult(status,b){
 if(status===200)return {outcome:'accepted'};
 if(status===410&&b?.reason==='Unregistered'&&Number.isSafeInteger(b.timestamp)&&b.timestamp>0)return {outcome:'unregistered',invalidated_at:b.timestamp};
 if(status===400&&['BadDeviceToken','DeviceTokenNotForTopic'].includes(b?.reason))return {outcome:'invalid_token'};
 return {outcome:status===429||status>=500? 'retry':'permanent'};
}
const b64=bytes=>btoa(String.fromCharCode(...bytes)).replaceAll('+','-').replaceAll('/','_').replace(/=+$/,'');
const encode=o=>b64(new TextEncoder().encode(JSON.stringify(o)));
export function createProvider({env=n=>Deno.env.get(n),now=Date.now,fetcher=fetch,clientFactory=options=>Deno.createHttpClient(options),http2Supported=typeof globalThis.Deno?.createHttpClient==='function',signAuthorization,scheduleTimer=setTimeout,cancelTimer=clearTimeout}={}){
 const ready=providerConfigured(env,http2Supported);let client,jwt,issuedAt=0;
 async function authorization(){
  if(jwt&&now()-issuedAt<50*60000&&now()>=issuedAt)return jwt;
  const pem=env('APNS_PRIVATE_KEY'),der=Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\s/g,'')),c=>c.charCodeAt(0));
  const key=await crypto.subtle.importKey('pkcs8',der,{name:'ECDSA',namedCurve:'P-256'},false,['sign']);
  const stamp=now(),unsigned=`${encode({alg:'ES256',kid:env('APNS_KEY_ID')})}.${encode({iss:env('APNS_TEAM_ID'),iat:Math.floor(stamp/1000)})}`;
  const sig=await crypto.subtle.sign({name:'ECDSA',hash:'SHA-256'},key,new TextEncoder().encode(unsigned));
  jwt=`${unsigned}.${b64(new Uint8Array(sig))}`;issuedAt=stamp;return jwt;
 }
 return {ready,async send(m,deadline){
  if(!ready||!UUID.test(m?.event_id??'')||!TOKEN.test(m?.token??'')||!['sandbox','production'].includes(m?.environment))return {outcome:'retry'};
  const expiry=Date.parse(m.expires_at),end=Math.min(deadline,now()+10000,expiry);
  if(!Number.isFinite(end)||end<=now())return {outcome:'retry'};
  let timer;const controller=new AbortController();
  try{return await Promise.race([(async()=>{
   const auth=await (signAuthorization?signAuthorization():authorization());if(now()>=end)return {outcome:'retry'};
   // Explicitly forbid HTTP/1 fallback. Hosted transport acceptance is outstanding.
   client??=clientFactory({http1:false,http2:true});
   const host=m.environment==='sandbox'?'https://api.sandbox.push.apple.com':'https://api.push.apple.com';
   const r=await fetcher(`${host}/3/device/${m.token}`,{method:'POST',client,redirect:'error',signal:controller.signal,headers:{authorization:`bearer ${auth}`,'content-type':'application/json','apns-topic':'com.kiko.travelcommunity','apns-push-type':'alert','apns-priority':'10','apns-expiration':String(Math.floor(expiry/1000)),'apns-collapse-id':m.event_id},body:JSON.stringify(notificationPayload(m.event_id))});
   let body={};if(r.status!==200&&r.body){const reader=r.body.getReader();let size=0,parts=[];try{while(true){const x=await reader.read();if(x.done)break;size+=x.value.length;if(size>4096)throw new Error();parts.push(x.value);}const all=new Uint8Array(size);let off=0;for(const x of parts){all.set(x,off);off+=x.length;}body=JSON.parse(new TextDecoder().decode(all));}finally{void reader.cancel().catch(()=>{});}}
   else if(r.body)void r.body.cancel().catch(()=>{});
   return classifyResult(r.status,body);
  })(),new Promise(resolve=>{timer=scheduleTimer(()=>{controller.abort();resolve({outcome:'retry'});},Math.max(1,end-now()));})]);
  }catch{return {outcome:'retry'};}finally{cancelTimer(timer);}
 },close(){client?.close();client=undefined;jwt=undefined;}};
}
