import {createHandler} from './import-core.mjs';
import {manifest,capabilityHash,expiresAt,requesterID} from './manifest.js';
function configuredKey(modern,legacy,prefix){const raw=Deno.env.get(modern);if(raw){const key=JSON.parse(raw)?.default;if(typeof key!=='string'||!key.startsWith(prefix))throw new Error('configuration');return key;}const key=Deno.env.get(legacy);if(!key)throw new Error('configuration');return key;}
const base=Deno.env.get('SUPABASE_URL');
if(base!=='https://dmbxaalmrqnypjprlwbx.supabase.co')throw new Error('project');
const publicKey=configuredKey('SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','sb_publishable_');
const serviceKey=configuredKey('SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','sb_secret_');
const sha=async bytes=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),x=>x.toString(16).padStart(2,'0')).join('');
async function service(path,options={}){return await fetch(base+path,{...options,headers:{apikey:serviceKey,...options.headers},signal:AbortSignal.timeout(15000)});}
async function rpc(user,session,action,payload){const r=await service('/rest/v1/rpc/social_action',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({p_user_id:user,p_session_id:session,p_action:action,p_payload:payload})});if(!r.ok)throw new Error('rpc');return await r.json();}
const handler=createHandler({capabilityHash,expiresAt,requesterID,manifest,
 authenticate:async authorization=>{if(authorization.length>8192||!/^Bearer [A-Za-z0-9_.-]+$/.test(authorization))return null;const r=await fetch(base+'/auth/v1/user',{headers:{apikey:publicKey,authorization},signal:AbortSignal.timeout(15000)});if(!r.ok)return null;return (await r.json()).id;},
 write:async({user_id,session_id,kind,asset,bytes})=>{
  const payload={id:asset.id,_image_hash:asset.sha256};
  const prepared=await rpc(user_id,session_id,kind+'_prepare',payload);
  const path=user_id+'/'+kind+'/'+asset.id+'.jpg';if(prepared._upload_path!==path)throw new Error('path');
  const stored=await service('/storage/v1/object/kiko-social/'+path,{method:'POST',headers:{'content-type':'image/jpeg','x-upsert':'false'},body:bytes});
  if(!stored.ok){await stored.body?.cancel();const existing=await service('/storage/v1/object/authenticated/kiko-social/'+path,{method:'GET'});if(!existing.ok||Number(existing.headers.get('content-length')??0)>1048576)throw new Error('storage');const copy=new Uint8Array(await existing.arrayBuffer());if(copy.length>1048576||await sha(copy)!==asset.sha256)throw new Error('immutable');}else await stored.body?.cancel();
  await rpc(user_id,session_id,kind+'_commit',{...payload,_media_validated:true});
  return {ok:true,user_id,kind,sha256:asset.sha256};
 }
});
Deno.serve(handler);
