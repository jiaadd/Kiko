import {validateBody, createHandler} from './index.js';
const id='10000000-0000-4000-8000-000000000001';
const conversation='10000000-0000-4000-8000-000000000002';
const assert=(value,message)=>{if(!value)throw new Error(message);};
const rejects=body=>{let failed=false;try{validateBody(body);}catch{failed=true;}assert(failed,'Unsafe call request accepted');};
Deno.test('call attempts accept only typed server-recorded starts and caller cancellation',()=>{
 for(const call_type of ['voice','video'])assert(validateBody({action:'call_start',id,conversation_id:conversation,call_type}).call_type===call_type,'Call type lost');
 assert(validateBody({action:'call_finish',id,conversation_id:conversation}).id===id,'Stable call ID lost');
 for(const call_type of ['audio','answered','',null,3])rejects({action:'call_start',id,conversation_id:conversation,call_type});
 for(const field of ['sender_id','user_id','status','duration','answered','body','image_base64'])rejects({action:'call_start',id,conversation_id:conversation,call_type:'voice',[field]:'forged'});
 rejects({action:'call_finish',id,conversation_id:conversation,status:'answered'});
 rejects({action:'call_start',id,call_type:'voice'});
});
Deno.test('call history actions retain verified identity and normal RPC error handling',async()=>{
 const session='20000000-0000-4000-8000-000000000001';
 const token=`e30.${btoa(JSON.stringify({sub:id,session_id:session,exp:Date.now()/1000+600})).replaceAll('=','')}.abc`;
 const calls=[];
 const env=name=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_test'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_test'})}[name]);
 const handler=createHandler({env,fetcher:async(url,options)=>{
  if(new URL(url).pathname==='/auth/v1/user')return Response.json({id});
  calls.push(JSON.parse(options.body));return Response.json({message:{id,body:'Outgoing voice call · Canceled',call_type:'voice',call_status:'canceled'}});
 }});
 const response=await handler(new Request('https://example.invalid',{method:'POST',headers:{apikey:'sb_publishable_test','content-type':'application/json',authorization:`Bearer ${token}`},body:JSON.stringify({action:'call_finish',id,conversation_id:conversation})}));
 assert(response.status===200,'Call endpoint rejected');
 assert(calls.length===1&&calls[0].p_user_id===id&&calls[0].p_session_id===session&&calls[0].p_action==='call_finish','Unverified call identity');
 assert((await response.json()).message.call_status==='canceled','Typed record discarded');
});
