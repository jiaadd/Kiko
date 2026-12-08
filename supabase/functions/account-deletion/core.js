import {UUID,keys,fail,reply,failure,config,checkKey,decode,readBody,transport} from './transport.js';
export function validateRequest(b){
 if(!keys(b,b?.action==='status'?['action']:['action','request_id','confirmation'])||!['request','status'].includes(b.action))fail('invalid_request');
 if(b.action==='request'&&(typeof b.request_id!=='string'||!UUID.test(b.request_id)||b.confirmation!=='DELETE'))fail('invalid_request');
}
export function createHandler({env=n=>Deno.env.get(n),fetcher=fetch,now=Date.now}={}){
 return async request=>{try{
  if(request.method!=='POST')fail('method_not_allowed');const cfg=config(env);await checkKey(request,env,cfg.pub);
  const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)fail('invalid_session');
  const end=now()+30000;const {call,rpc}=transport({fetcher,...cfg,deadline:()=>end,now});
  const user=await call('/auth/v1/user',undefined,{auth:token});let claims;try{claims=decode(token.split('.')[1]);}catch{fail('invalid_session');}
  if(!UUID.test(user?.id??'')||user.is_anonymous===true||claims.sub!==user.id||claims.role!=='authenticated'||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=now()/1000)fail('invalid_session');
  const args={p_user_id:user.id,p_session_id:claims.session_id};
  // Real database session existence/expiry gate BEFORE parsing any body, including
  // malformed bodies. Pending owners retain receipt access until physical purge.
  const status=await rpc('account_deletion_action',{...args,p_action:'status',p_payload:{}});
  const b=await readBody(request,4096,'invalid_request',end,now);validateRequest(b);const {action,...payload}=b;
  const result=action==='status'?status:await rpc('account_deletion_action',{...args,p_action:action,p_payload:payload});
  // Only canonical public fields cross the endpoint.
  if(result?.status==='none'&&action==='status')return reply(200,{status:'none'});
  if(!['accepted','processing'].includes(result?.status)||!UUID.test(result.request_id??'')||typeof result.requested_at!=='string')fail();
  return reply(200,{status:result.status,request_id:result.request_id,requested_at:result.requested_at});
 }catch(e){return failure(e);}};
}
