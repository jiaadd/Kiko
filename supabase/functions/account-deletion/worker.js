import {UUID,keys,fail,reply,failure,config,readBody,transport} from './transport.js';
// Capability grants only one claim. Every deletion path comes from a leased SQL
// manifest; no callers supply paths, owners, job IDs or worker action names.
export function createWorkerHandler({env=n=>Deno.env.get(n),fetcher=fetch,now=Date.now}={}){
 return async request=>{
  const end=now()+50000;let claim,step;let attempted=0;
  try{
   if(request.method!=='POST')fail('method_not_allowed');
   const b=await readBody(request,256,'invalid_wake',Math.min(end,now()+5000),now);
   if(!keys(b,['token'])||typeof b.token!=='string'||!/^[0-9a-f]{64}$/.test(b.token))fail('invalid_wake');
   const cfg=config(env,true);const {call,rpc}=transport({fetcher,...cfg,deadline:()=>end,now});
   claim=await rpc('account_deletion_claim',{p_token:b.token});
   if(claim?.kind==='empty')return reply(200,{processed:0,attempted:0});
   if(!['account','media'].includes(claim?.kind)||!UUID.test(claim.request_id??'')||!UUID.test(claim.lease_token??''))fail();
   step=action=>rpc('account_deletion_step',{p_request_id:claim.request_id,p_lease_token:claim.lease_token,p_action:action,p_payload:{}});
   const media=claim.kind==='media';
   // Reserve network budget; an expired invocation leaves durable lease expiry.
   while(now()<end-2000){
    const manifest=await step(media?'media_manifest':'manifest');
    if(!Array.isArray(manifest?.objects)||manifest.objects.length>100)fail();
    const groups=new Map();
    for(const o of manifest.objects){if(!keys(o,['bucket_id','name'])||typeof o.bucket_id!=='string'||!o.bucket_id.length||typeof o.name!=='string'||!o.name.length)fail();if(!groups.has(o.bucket_id))groups.set(o.bucket_id,[]);groups.get(o.bucket_id).push(o.name);}
    for(const [bucket,prefixes] of groups){if(now()>=end-2000)return reply(200,{processed:1,attempted});await call(`/storage/v1/object/${encodeURIComponent(bucket)}`,{prefixes},{method:'DELETE'});attempted+=prefixes.length;}
    if(media){await step('media_finish');break;}
    // Re-read SQL metadata after every Storage reply, including success/partial
    // success. Never treat DELETE's response as proof of absence.
    if(groups.size)continue;
    if(manifest.phase==='requested'){const purged=await step('purge');if(purged.retry)break;}
    await step('finish');break;
   }
   return reply(200,{processed:1,attempted});
  }catch(e){
   // Bounded retries release leases when possible. Deadline/network loss leaves
   // the lease for expiry; no unbounded followup work or public diagnostic data.
   if(step&&now()<end-2000){try{await step(claim.kind==='media'?'media_retry':'retry');}catch{/* lease expiry is authoritative recovery */}}
   return failure(e,true);
  }
 };
}
