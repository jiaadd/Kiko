import {UUID,keys,fail,reply,failure,readBody,config,transport} from './transport.js';
import {createProvider} from './provider.js';
export function createWorker({env=n=>Deno.env.get(n),fetcher=fetch,now=Date.now,rpc:injected,providerFactory=()=>createProvider({env,fetcher,now})}={}){
 return async request=>{let provider;try{
  if(request.method!=='POST')fail('method_not_allowed');const end=now()+50000;
  const b=await readBody(request,256,'invalid_wake',Math.min(end,now()+5000),now);
  if(!keys(b,['token'])||Object.keys(b).length!==1||typeof b.token!=='string'||!/^[0-9a-f]{64}$(?![\s\S])/.test(b.token))fail('invalid_wake');
  const rpc=injected??transport({fetcher,...config(env,true),deadline:()=>end,now}).rpc;
  const batch=await rpc('push_claim',{p_token:b.token});
  if(batch===null)return reply(200,{accepted:0});
  if(!UUID.test(batch?.batch_id??'')||!UUID.test(batch?.lease_token??'')||!Array.isArray(batch.delivery_ids)||batch.delivery_ids.length>100||batch.delivery_ids.some(id=>!UUID.test(id)))fail();
  // Unknown/replayed wake has already failed before even creating the adapter.
  provider=providerFactory();let index=0,accepted=0;
  const step=(action,payload={})=>rpc('push_step',{p_batch_id:batch.batch_id,p_lease_token:batch.lease_token,p_action:action,p_payload:payload});
  async function lane(){while(index<batch.delivery_ids.length&&now()<end-1000){
   const id=batch.delivery_ids[index++];let m;try{m=await step('manifest',{delivery_id:id});}catch{return;}
   if(!m)continue;
   if(m.delivery_id!==id||!UUID.test(m.event_id??'')||!UUID.test(m.version??'')||!/^([0-9a-f]{2}){1,1024}$(?![\s\S])/.test(m.token??'')||!['sandbox','production'].includes(m.environment)||!Number.isFinite(Date.parse(m.expires_at)))continue;
   if(now()>=end-1000)break;
   let result={outcome:'retry'};try{if(provider.ready)result=await provider.send(m,end-500);}catch{}
   if(!['accepted','retry','permanent','invalid_token','unregistered'].includes(result?.outcome))result={outcome:'retry'};
   const payload={delivery_id:id,outcome:result.outcome};if(result.outcome==='unregistered'){if(!Number.isSafeInteger(result.invalidated_at)||result.invalidated_at<=0)payload.outcome='permanent';else payload.invalidated_at=result.invalidated_at;}
   try{await step('result',payload);if(payload.outcome==='accepted')accepted++;}catch{return;}
  }}
  await Promise.all(Array.from({length:Math.min(4,batch.delivery_ids.length)},lane));
  if(now()<end)await step('finish');return reply(200,{accepted});
 }catch(e){return failure(e,true);}finally{try{provider?.close();}catch{}}};
}
