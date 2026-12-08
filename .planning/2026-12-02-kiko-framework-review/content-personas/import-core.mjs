const MAX=1500000;
const response=(status,value)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json','cache-control':'no-store'}});
const hash=async value=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',value)),x=>x.toString(16).padStart(2,'0')).join('');
function equal(a,b){if(a.length!==b.length)return false;let n=0;for(let i=0;i<a.length;i++)n|=a.charCodeAt(i)^b.charCodeAt(i);return n===0;}
export function createHandler({capabilityHash,expiresAt,requesterID,manifest,now=Date.now,authenticate,write}) {
 return async request=>{try{
  if(now()>=expiresAt)return response(410,{code:'closed'});
  if(request.method!=='POST')return response(405,{code:'method_not_allowed'});
  const capability=request.headers.get('x-import-capability')??'';
  if(capability.length>512||!equal(await hash(new TextEncoder().encode(capability)),capabilityHash))return response(403,{code:'forbidden'});
  if(await authenticate(request.headers.get('authorization')??'')!==requesterID)return response(403,{code:'forbidden'});
  if(!/^application\/json(?:;|$)/i.test(request.headers.get('content-type')??''))return response(400,{code:'invalid_input'});
  const length=request.headers.get('content-length');
  if(length!==null&&(!/^\d+$/.test(length)||Number(length)>MAX))return response(413,{code:'too_large'});
  if(!request.body)return response(400,{code:'invalid_input'});
  const reader=request.body.getReader(),chunks=[];let size=0;
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>MAX){await reader.cancel();return response(413,{code:'too_large'});}chunks.push(value);}
  const raw=new Uint8Array(size);let at=0;for(const chunk of chunks){raw.set(chunk,at);at+=chunk.length;}
  let body;try{body=JSON.parse(new TextDecoder().decode(raw));}catch{return response(400,{code:'invalid_input'});}
  if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).some(k=>!['user_id','session_id','kind','image_base64'].includes(k))||typeof body.session_id!=='string'||!body.session_id||!Object.hasOwn(manifest,body.user_id)||!Object.hasOwn(manifest[body.user_id],body.kind))return response(400,{code:'invalid_input'});
  if(typeof body.image_base64!=='string'||!body.image_base64||body.image_base64.length>1400000||!/^([A-Za-z0-9+/]{4})*([A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(body.image_base64))return response(400,{code:'invalid_input'});
  const bytes=Uint8Array.from(atob(body.image_base64),c=>c.charCodeAt(0)),asset=manifest[body.user_id][body.kind];
  if(bytes.length>1048576||bytes.length<5||bytes[0]!==255||bytes[1]!==216||bytes[2]!==255||bytes.at(-2)!==255||bytes.at(-1)!==217||await hash(bytes)!==asset.sha256)return response(400,{code:'invalid_input'});
  if(now()>=expiresAt)return response(410,{code:'closed'});
  return response(200,await write({user_id:body.user_id,session_id:body.session_id,kind:body.kind,asset,bytes}));
 }catch{return response(503,{code:'import_unavailable'});}};
}
