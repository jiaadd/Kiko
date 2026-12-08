// Regression SOURCE ONLY. Not executed in this task.
import {createHandler,validateRequest} from '../functions/support/core.js';
const assert=(v,m)=>{if(!v)throw new Error(m);};
const jwt=role=>`x.${btoa(JSON.stringify({role}))}.x`;
const env=n=>({SUPABASE_URL:'https://example.invalid',SUPABASE_ANON_KEY:jwt('anon'),SUPABASE_SERVICE_ROLE_KEY:jwt('service_role')}[n]);
Deno.test('Focus1 auth precedes malformed and oversized request bodies',async()=>{
 let calls=0;const handler=createHandler({env,fetcher:()=>{calls++;throw new Error('must not fetch');}});
 for(const body of ['{','x'.repeat(40000)]){const response=await handler(new Request('https://example.invalid',{method:'POST',headers:{apikey:jwt('anon'),'content-type':'application/json'},body}));assert(response.status===401,'anonymous body must be ignored');assert(calls===0,'must not call RPC');}
});
Deno.test('Focus2 caller cannot choose owner, review status or ambiguous cursor',()=>{
 for(const b of [{action:'reports',user_id:crypto.randomUUID()},{action:'report',id:crypto.randomUUID(),source:'video',status:'resolved'},{action:'reports',cursor:{timestamp:'2026-12-03T00:00:00.123456Z',id:crypto.randomUUID()}}]){
 let error;try{validateRequest(b);}catch(e){error=e;}assert(error?.code==='invalid_request','must reject privileged or ambiguous fields');
 }
});
Deno.test('Focus3 collision-safe cursor accepts lossless six-digit timestamps',()=>{validateRequest({action:'reports',limit:20,cursor:{timestamp:'2026-12-03T00:00:00.123456Z',id:crypto.randomUUID(),source:'social'}});});
Deno.test('Focus1 real Auth identity and session bind RPC; Focus2 owner injection never reaches database',async()=>{
 const user='11111111-1111-4111-8111-111111111111',session='22222222-2222-4222-8222-222222222222';
 const token=`x.${btoa(JSON.stringify({sub:user,role:'authenticated',session_id:session,exp:Date.now()/1000+600})).replaceAll('=','').replaceAll('+','-').replaceAll('/','_')}.x`;
 let rpcPayload;
 const handler=createHandler({env,fetcher:async(url,options)=>{
  if(url.pathname==='/auth/v1/user')return new Response(JSON.stringify({id:user,is_anonymous:false}));
  rpcPayload=JSON.parse(options.body);return new Response(JSON.stringify({items:[]}));
 }});
 const request=body=>new Request('https://example.invalid',{method:'POST',headers:{apikey:jwt('anon'),authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify(body)});
 let r=await handler(request({action:'reports'}));assert(r.status===200,'valid read failed');assert(rpcPayload.p_user_id===user&&rpcPayload.p_session_id===session,'identity binding missing');
 rpcPayload=undefined;r=await handler(request({action:'reports',user_id:crypto.randomUUID()}));assert(r.status===400&&rpcPayload===undefined,'caller selected another owner');
});
