import {UUID,keys,fail,reply,failure,config,checkKey,decode,readBody,transport} from './transport.js';
import {providerConfigured} from './provider.js';
export function validateRequest(b){
 const fields={status:['action','environment'],prepare:['action','request_id','token','environment'],register:['action','request_id','challenge_id','token','environment','detach_token'],resolve:['action','event_id'],unregister:['action','registration_id']}[b?.action];
 if(!fields||!keys(b,fields)||Object.keys(b).length!==fields.length)fail('invalid_request');
 for(const k of ['request_id','challenge_id','event_id','registration_id'])if(k in b&&(typeof b[k]!=='string'||!UUID.test(b[k])))fail('invalid_request');
 if('environment' in b&&!['sandbox','production'].includes(b.environment))fail('invalid_request');
 if('token' in b&&(typeof b.token!=='string'||!/^([0-9a-f]{2}){1,1024}$(?![\s\S])/.test(b.token)||!['sandbox','production'].includes(b.environment)))fail('invalid_request');
 if('detach_token' in b&&(typeof b.detach_token!=='string'||!/^[0-9a-f]{64}$(?![\s\S])/.test(b.detach_token)))fail('invalid_request');
}
export function createHandler({env=n=>Deno.env.get(n),fetcher=fetch,now=Date.now,providerReady=()=>providerConfigured(env)}={}){
 return async request=>{try{
  if(request.method!=='POST')fail('method_not_allowed');const cfg=config(env);await checkKey(request,env,cfg.pub);
  const token=/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i.exec(request.headers.get('authorization')??'')?.[1];if(!token||token.length>8192)fail('invalid_session');
  const end=now()+15000;const {call,rpc}=transport({fetcher,...cfg,deadline:()=>end,now});
  const user=await call('/auth/v1/user',undefined,{auth:token});let claims;try{claims=decode(token.split('.')[1]);}catch{fail('invalid_session');}
  if(!UUID.test(user?.id??'')||user.is_anonymous===true||claims.sub!==user.id||claims.role!=='authenticated'||!UUID.test(claims.session_id??'')||!Number.isFinite(claims.exp)||claims.exp<=now()/1000)fail('invalid_session');
  const args={p_user_id:user.id,p_session_id:claims.session_id};
  // Actual DB session/availability before parsing ANY request body.
  const status=await rpc('push_action',{...args,p_action:'status',p_payload:{environment:'sandbox'}});
  const b=await readBody(request,4096,'invalid_request',end,now);validateRequest(b);
  if(b.action==='status'){const current=await rpc('push_action',{...args,p_action:'status',p_payload:{environment:b.environment}});return reply(200,{configured:current?.configured===true&&providerReady(),registered:current?.registered===true,registration_id:UUID.test(current?.registration_id??'')?current.registration_id:null});}
  if(['prepare','register'].includes(b.action)&&(!providerReady()||status?.configured!==true))fail();
  const {action,...payload}=b;const r=await rpc('push_action',{...args,p_action:action,p_payload:payload});
  if(action==='prepare'&&UUID.test(r?.challenge_id??'')&&typeof r.expires_at==='string')return reply(200,{challenge_id:r.challenge_id,expires_at:r.expires_at});
  if(action==='register'&&UUID.test(r?.registration_id??''))return reply(200,{registration_id:r.registration_id});
  if(action==='unregister'&&r?.unregistered===true)return reply(200,{unregistered:true});
  if(action==='resolve'&&['conversation','profile','video'].includes(r?.kind)&&UUID.test(r?.target_id??''))return reply(200,{kind:r.kind,target_id:r.target_id});
  fail();
 }catch(e){return failure(e);}};
}
export function createDetachHandler({env=n=>Deno.env.get(n),fetcher=fetch,now=Date.now,rpc:injected}={}){
 return async request=>{try{
  if(request.method!=='POST')fail('method_not_allowed');const end=now()+5000;
  const b=await readBody(request,256,'invalid_request',end,now);
  if(!keys(b,['detach_token'])||Object.keys(b).length!==1||typeof b.detach_token!=='string'||!/^[0-9a-f]{64}$(?![\s\S])/.test(b.detach_token))fail('invalid_request');
  const rpc=injected??transport({fetcher,...config(env,true),deadline:()=>end,now}).rpc;
  await rpc('push_detach',{p_token:b.detach_token});return reply(200,{detached:true});
 }catch(e){return failure(e);}};
}
