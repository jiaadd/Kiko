// Real Edge handler; controlled Auth/RPC HTTP transport, no external network.
import {createHandler} from './index.js';
const uid='11111111-1111-4111-8111-111111111111',sid='22222222-2222-4222-8222-222222222222',comment='33333333-3333-4333-8333-333333333333',report='44444444-4444-4444-8444-444444444444';
const eq=(a,b)=>{if(JSON.stringify(a)!==JSON.stringify(b))throw Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);};
const enc=o=>btoa(JSON.stringify(o)).replaceAll('=','').replaceAll('+','-').replaceAll('/','_');
const token=`${enc({alg:'HS256'})}.${enc({sub:uid,session_id:sid,exp:4102444800})}.fake`;
const env=n=>({SUPABASE_URL:'https://example.supabase.co',SUPABASE_PUBLISHABLE_KEYS:'{"default":"sb_publishable_test"}',SUPABASE_SECRET_KEYS:'{"default":"sb_secret_test"}'}[n]);
const json=(body,status=200)=>new Response(JSON.stringify(body),{status,headers:{'content-type':'application/json'}});
const valid={action:'report_comment',comment_id:comment,report_id:report,reason:'harassment',details:'Specific comment concern'};
function fixture(error=null){
 const requests=[];
 const run=createHandler({env,fetcher:async(url,options)=>{
  requests.push({path:new URL(url).pathname,options});
  if(new URL(url).pathname==='/auth/v1/user')return json({id:uid});
  eq(new URL(url).pathname,'/rest/v1/rpc/community_action');eq(options.headers.apikey,'sb_secret_test');eq(options.headers.authorization,undefined);
  const body=JSON.parse(options.body);eq(body.p_user_id,uid);eq(body.p_session_id,sid);eq(body.p_action,'report_comment');eq(body.p_payload,valid);
  return error?json({code:'P0001',message:error,details:'private SQL diagnostic'},400):json({ok:true});
 }});
 return {requests,run:body=>run(new Request('https://example.supabase.co/functions/v1/community',{method:'POST',headers:{'content-type':'application/json',apikey:'sb_publishable_test',authorization:`Bearer ${token}`},body:JSON.stringify(body)}))};
}
Deno.test('Comment report binds verified actor/session and exact actual-comment contract',async()=>{
 const {run,requests}=fixture();const result=await run(valid);eq(result.status,200);eq(await result.json(),{ok:true});eq(result.headers.get('cache-control'),'no-store');eq(requests.length,2);
});
for(const [name,changed] of [
 ['missing comment',{comment_id:undefined}],['missing UUID',{report_id:undefined}],['retarget field',{id:comment}],['injected author',{author_id:uid}],
 ['invented reason',{reason:'ban'}],['nonstring details',{details:{body:'private'}}],['oversized details',{details:'x'.repeat(1001)}],['private outcome',{outcome:'content_removed'}]
])Deno.test(`Comment report rejects ${name} before Auth/RPC`,async()=>{
 const {run,requests}=fixture();const result=await run({...valid,...changed});eq(result.status,400);eq((await result.json()).code,'invalid_input');eq(requests.length,0);
});
for(const [error,status,message] of [
 ['comment_unavailable',404,'This comment is unavailable.'],
 ['content_not_allowed',400,'This text is not allowed. Please edit it and try again.'],
 ['report_conflict',409,'This report cannot be changed.']
])Deno.test(`Community safely presents ${error} without upstream diagnostics`,async()=>{
 const {run}=fixture(error);const result=await run(valid);eq(result.status,status);eq(await result.json(),{code:error,message});
});
