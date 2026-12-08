import {test} from 'node:test';
import assert from 'node:assert/strict';
import {validateRequest,createHandler} from '../functions/trip-planner/core.js';
import {normalizePlan,tripProvider} from '../functions/trip-planner/provider.js';
const id='10000000-0000-4000-8000-000000000001',sid='20000000-0000-4000-8000-000000000001';
const draft={destination:'Kyoto',days:2,budget_usd:500,style:'relaxed',preferences:'Quiet gardens'};
const document={title:'Quiet Kyoto',budget_summary:'Allocate USD500 across meals, transport and activities.',days:[1,2].map(day=>({day,morning:'Visit a nearby garden.',afternoon:'Explore the local streets.',evening:'Have a relaxed dinner.',transport:'Use local transit between neighborhoods.'})),packing:[{id:'item-1',text:'Comfortable shoes',packed:false}]};
test('generation bounds reject days, budget, style, unknown owner and price',()=>{
 for(const d of [{...draft,days:0},{...draft,days:8},{...draft,days:2.5},{...draft,budget_usd:0},{...draft,budget_usd:100001},{...draft,style:'paid'},{...draft,preferences:'x'.repeat(501)}])assert.throws(()=>validateRequest({action:'generate',request_id:id,draft:d}),/./);
 for(const extra of [{user_id:id},{price:1},{model:'other'}])assert.throws(()=>validateRequest({action:'generate',request_id:id,draft,...extra}),/./);
 assert.doesNotThrow(()=>validateRequest({action:'generate',request_id:id,draft}));
});
test('update requires operation identity, positive revision and complete valid document',()=>{
 assert.throws(()=>validateRequest({action:'update_trip',trip_id:id,revision:0,operation_id:id,document}),/./);
 assert.throws(()=>validateRequest({action:'update_trip',trip_id:id,revision:1,operation_id:id,document:{...document,days:[]}}),/./);
 assert.doesNotThrow(()=>validateRequest({action:'update_trip',trip_id:id,revision:1,operation_id:id,document}));
});
test('plan normalization preserves every day and checklist state but rejects missing days and duplicate ids',()=>{
 assert.deepEqual(normalizePlan(document,2),document);
 for(const bad of [{...document,days:document.days.slice(1)},{...document,days:[document.days[0],document.days[0]]},{...document,packing:[document.packing[0],document.packing[0]]},{...document,title:''},{...document,days:[{...document.days[0],morning:''},document.days[1]]}])assert.throws(()=>normalizePlan(bad,2),/./);
});
test('provider sends only trip fields to fixed free model and converts model checklist',async()=>{
 let sent;const provider=tripProvider(n=>n==='SILICONFLOW_API_KEY'?'fixture-key':null,async(url,init)=>{
  sent={url,body:JSON.parse(init.body),headers:init.headers};return Response.json({object:'chat.completion',choices:[{index:0,finish_reason:'stop',message:{role:'assistant',content:JSON.stringify({...document,packing:['Comfortable shoes']})}}]});
 });
 assert.equal(provider.ready,true);assert.deepEqual(await provider.generate(draft),document);
 assert.equal(sent.url,'https://api.siliconflow.cn/v1/chat/completions');assert.equal(sent.body.model,'Qwen/Qwen3-8B');assert.equal(sent.body.enable_thinking,false);
 assert.deepEqual(JSON.parse(sent.body.messages[1].content),draft);assert.equal(sent.body.messages.length,2);
});
test('provider rejects truncation, invalid JSON, incomplete days, tools and missing key',async()=>{
 for(const change of [{finish_reason:'length'},{message:{role:'assistant',content:'not json'}},{message:{role:'assistant',content:JSON.stringify({...document,days:[]})}},{message:{role:'assistant',content:JSON.stringify(document),tool_calls:[]}}]){
  const provider=tripProvider(()=> 'fixture-key',async()=>Response.json({object:'chat.completion',choices:[{index:0,finish_reason:'stop',message:{role:'assistant',content:JSON.stringify(document)},...change}]}));await assert.rejects(()=>provider.generate(draft));
 }
 let calls=0;await assert.rejects(()=>tripProvider(()=>null,async()=>{calls++;}).generate(draft));assert.equal(calls,0);
});
const jwt=['e30',Buffer.from(JSON.stringify({sub:id,session_id:sid,role:'authenticated',exp:4102444800})).toString('base64url'),'sig'].join('.');
const pub='sb_publishable_fixture_key_long',secret='sb_secret_fixture_key_long';
function harness(behavior,generate=async()=>document){
 const calls=[];let generated=0;
 const handler=createHandler({env:n=>({SUPABASE_URL:'https://fixture.invalid',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:pub}),SUPABASE_SECRET_KEYS:JSON.stringify({default:secret})})[n],fetcher:async(url,init)=>{
  const path=new URL(url).pathname,b=init.body?JSON.parse(init.body):null;calls.push({path,body:b});return Response.json(path==='/auth/v1/user'?{id,is_anonymous:false}:await behavior(path,b));
 },provider:()=>({ready:true,generate:async d=>{generated++;return generate(d);}})});
 const send=(body,auth=true)=>handler(new Request('https://fixture.invalid/trip-planner',{method:'POST',headers:{apikey:pub,'content-type':'application/json',...(auth?{authorization:'Bearer '+jwt}:{})},body:JSON.stringify(body)}));
 return {calls,send,count:()=>generated};
}
test('generation uses persisted draft and fenced finish then session-checked status',async()=>{
 const h=harness((path,b)=>path.endsWith('trip_finish')?{ok:true}:b.p_action==='generate'?{_work:{fence:sid,draft}}:{request:{request_id:id,status:'completed',trip_id:id},wallet:{available:80,reserved:0}});
 const r=await h.send({action:'generate',request_id:id,draft});assert.equal(r.status,200);assert.equal(h.count(),1);
 assert.deepEqual(h.calls.map(x=>x.path),['/auth/v1/user','/rest/v1/rpc/trip_action','/rest/v1/rpc/trip_finish','/rest/v1/rpc/trip_action']);
 assert.equal(h.calls[2].body.p_fence,sid);assert.deepEqual(h.calls[2].body.p_document,document);assert.equal(h.calls[1].body.p_user_id,id);assert.equal(h.calls[1].body.p_session_id,sid);
 assert.equal((await r.json())._work,undefined);
});
test('exact retry and free reads never invoke provider',async()=>{
 const h=harness(()=>({request:{request_id:id,status:'completed',trip_id:id}}));
 for(const body of [{action:'generate',request_id:id,draft},{action:'status',request_id:id},{action:'bootstrap'},{action:'trips'},{action:'trip',trip_id:id}])assert.equal((await h.send(body)).status,200);
 assert.equal(h.count(),0);assert(h.calls.filter(x=>x.path.endsWith('trip_action')).every(x=>!('price'in x.body.p_payload)));
});
test('provider failure releases through finisher and returns authoritative status',async()=>{
 const h=harness((path,b)=>path.endsWith('trip_finish')?{}:b.p_action==='generate'?{_work:{fence:sid,draft}}:{request:{status:'failed',error_code:'generation_failed'},wallet:{available:100,reserved:0}},async()=>{throw Error('provider down');});
 const r=await h.send({action:'generate',request_id:id,draft});assert.equal(r.status,200);assert.equal((await r.json()).request.status,'failed');assert.equal(h.calls[2].body.p_error,'generation_failed');assert.equal(h.calls[2].body.p_document,null);
});
test('anonymous generation cannot reach RPC or provider',async()=>{
 const h=harness(()=>({}));const r=await h.send({action:'generate',request_id:id,draft},false);assert.equal(r.status,401);assert.equal(h.calls.length,0);assert.equal(h.count(),0);
});
