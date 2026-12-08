// Local regressions use synthetic fetch responses; no provider or database network.
import {validateRequest,createHandler} from '../functions/assistant/core.js';
import {decodeOutput,providerService} from '../functions/assistant/provider.js';
const assert=(v,message='assertion failed')=>{if(!v)throw Error(message);};
const rejects=(f)=>{let failed=false;try{f();}catch{failed=true;}assert(failed);};
const rejectsAsync=async(f)=>{let error;try{await f();}catch(e){error=e;}assert(error?.code==='generation_failed','must reject with curated generation_failed');assert(error.message==='A reply could not be completed. Please try again.');};
// Both fixtures keep format/error tests independent from the separate key-name test.
const providerEnv=n=>['SILICONFLOW_API_KEY','OPENAI_API_KEY'].includes(n)?'fixture-key':undefined;
const completion=(content='Visit Paris.')=>({id:'chatcmpl-fixture',object:'chat.completion',created:1796342400,model:'Qwen/Qwen3-8B',choices:[{index:0,message:{role:'assistant',content},finish_reason:'stop'}],usage:{prompt_tokens:10,completion_tokens:5,total_tokens:15}});
const id='12345678-1234-4234-8234-123456789abc';
Deno.test('strict allowlists reject internal pricing/model/context and malformed cursor',()=>{
 for(const extra of ['amount','diamonds','model','url','role','context','worker_fence','provider_ready']) rejects(()=>validateRequest({action:'submit',request_id:id,conversation_id:id,question:'Paris?', [extra]:5}));
 rejects(()=>validateRequest({action:'history',conversation_id:id,cursor:{timestamp:'tomorrow',id}}));
 rejects(()=>validateRequest({action:'accept_consent',version:'future'}));
 rejects(()=>validateRequest({action:'submit',request_id:id,conversation_id:id,question:' '.repeat(3)}));
 rejects(()=>validateRequest({action:'submit',request_id:id,conversation_id:id,question:'x'.repeat(2001)}));
 rejects(()=>validateRequest({action:'status',request_id:'invalid'}));
 rejects(()=>validateRequest({action:'status',request_id:id,answer:'untrusted',verified:true}));
 rejects(()=>validateRequest({action:'accept_consent',version:'siliconflow-v1',recipient:'SiliconFlow',user_id:id}));
 rejects(()=>validateRequest({action:'finish',request_id:id,answer:'untrusted'}));
 validateRequest({action:'submit',request_id:id,conversation_id:id,question:' Paris? '});
});
Deno.test('only current SiliconFlow consent authorizes the new provider',()=>{
 validateRequest({action:'accept_consent',version:'siliconflow-v1',recipient:'SiliconFlow'});
 for(const version of ['openai-v1','groq-v1','future'])rejects(()=>validateRequest({action:'accept_consent',version,recipient:'SiliconFlow'}));
});
Deno.test('current consent version without the exact recipient cannot authorize a stale client',()=>{
 rejects(()=>validateRequest({action:'accept_consent',version:'siliconflow-v1'}));
 for(const recipient of ['OpenAI','Groq','siliconflow','',null])rejects(()=>validateRequest({action:'accept_consent',version:'siliconflow-v1',recipient}));
});
Deno.test('provider returns one completed assistant answer and discards reasoning metadata',()=>{
 const good=completion('  Visit Paris.  ');
 good.choices[0].message.reasoning_content='private chain of thought';
 good.choices[0].message.reasoning='another private reasoning field';
 assert(decodeOutput(good)==='Visit Paris.');
});
Deno.test('provider answer limit counts Unicode characters',()=>{
 assert(decodeOutput(completion('🌍'.repeat(12000)))==='🌍'.repeat(12000));
 for(const content of ['','   ',null,5,['text'],{text:'text'},'🌍'.repeat(12001)])rejects(()=>decodeOutput(completion(content)));
});
Deno.test('provider rejects incomplete, nontext, embedding, multiple, tool and refusal responses',()=>{
 const good=completion();
 const choice=good.choices[0];
 for(const finish_reason of [undefined,null,'length','tool_calls','function_call','content_filter','error'])rejects(()=>decodeOutput({...good,choices:[{...choice,finish_reason}]}));
 for(const message of [null,{role:'user',content:'Wrong role'},{role:'assistant',content:[{type:'text',text:'Not plain text'}]},
  {...choice.message,tool_calls:[{id:'call-fixture',type:'function',function:{name:'search',arguments:'{}'}}]},
  {...choice.message,function_call:{name:'search',arguments:'{}'}},
  {...choice.message,refusal:'Refused'}, {...choice.message,audio:{data:'not-text'}}])rejects(()=>decodeOutput({...good,choices:[{...choice,message}]}));
 for(const bad of [null,{}, {...good,error:{message:'private upstream error'}},{...good,object:'list',data:[{object:'embedding',embedding:[0.1]}]},
  {...good,object:'chat.completion.chunk'}, {...good,choices:[]},{...good,choices:[choice,choice]},
  {...good,choices:[{...choice,index:1}]}, {status:'completed',output:[{type:'message',role:'assistant',content:[{type:'output_text',text:'Old protocol'}]}]}])rejects(()=>decodeOutput(bad));
});
Deno.test('missing SiliconFlow key stays unavailable without reading another vendor secret or making HTTP',async()=>{
 let calls=0;
 for(const key of [undefined,'',' \n ']){
  const reads=[];
  const absent=providerService(n=>{reads.push(n);return n==='SILICONFLOW_API_KEY'?key:'obsolete-vendor-key';},async()=>{calls++;throw Error('must not fetch');});
  assert(absent.ready===false);
  await rejectsAsync(()=>absent.generate([],'Paris?'));
  assert(JSON.stringify(reads)==='["SILICONFLOW_API_KEY"]');
 }
 assert(calls===0);
});
Deno.test('invalid auth must not reach assistant RPC or return wallet/history',async()=>{
 let calls=0;const handler=createHandler({env:n=>({SUPABASE_URL:'https://fixture.invalid',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_fixture_public_key'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_fixture_service_key'})})[n],fetcher:async()=>{calls++;return new Response('{}',{status:401});},provider:()=>({ready:false})});
 const r=await handler(new Request('https://fixture.invalid/assistant',{method:'POST',headers:{apikey:'sb_publishable_fixture_public_key','content-type':'application/json'},body:JSON.stringify({action:'bootstrap'})}));
 const b=await r.json();assert(r.status===401&&b.code==='invalid_session'&&!b.wallet&&!b.request&&calls===0);
});
// Stateless HTTP harness: fake service outputs, no database/provider network.
const pub='sb_publishable_fixture_public_key',secret='sb_secret_fixture_service_key';
const jwt=(claims)=>['e30',btoa(JSON.stringify(claims)).replaceAll('=','').replaceAll('+','-').replaceAll('/','_'),'sig'].join('.');
const claims={sub:id,session_id:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',role:'authenticated',exp:4102444800};
function harness(service,action){
 const calls=[];const env=n=>({SUPABASE_URL:'https://fixture.invalid',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:pub}),SUPABASE_SECRET_KEYS:JSON.stringify({default:secret})})[n];
 const fetcher=async(url,opts)=>{const path=new URL(url).pathname;const b=opts.body?JSON.parse(opts.body):null;calls.push({path,b});return new Response(JSON.stringify(path==='/auth/v1/user'?{id,is_anonymous:false}:await action(path,b)),{headers:{'content-type':'application/json'}});};
 return {calls,send:async(b,override=claims)=>createHandler({env,fetcher,provider:()=>service})(new Request('https://fixture.invalid/assistant',{method:'POST',headers:{apikey:pub,authorization:`Bearer ${jwt(override)}`,'content-type':'application/json'},body:JSON.stringify(b)}))};
}
// Synthetic authenticated coverage is separate from deployment acceptance.
Deno.test('authenticated malformed bodies reject after Auth but before RPC or provider',async()=>{
 const bodies=[
  {action:'submit',request_id:id,conversation_id:id,question:'Paris?',diamonds:0},
  {action:'submit',request_id:id,conversation_id:id,question:'Paris?',model:'untrusted',url:'https://example.invalid'},
  {action:'status',request_id:id,answer:'untrusted',verified:true},
  {action:'submit',request_id:id,conversation_id:id,question:'x'.repeat(2001)},
  {action:'status',request_id:'invalid'},
  {action:'history',conversation_id:id,cursor:{timestamp:'invalid',id}},
  {action:'accept_consent',version:'siliconflow-v1',recipient:'SiliconFlow',user_id:id},
  {action:'accept_consent',version:'openai-v1'},
  {action:'accept_consent',version:'siliconflow-v1'},
  {action:'accept_consent',version:'siliconflow-v1',recipient:'OpenAI'},
  {action:'finish',request_id:id,answer:'untrusted'}
 ];
 for(const body of bodies){
  const h=harness({ready:true,generate:()=>{throw Error('must not generate');}},()=>{throw Error('must not reach RPC');});
  const response=await h.send(body);const data=await response.json();
  assert(response.status===400&&data.code==='invalid_request');
  assert(h.calls.length===1&&h.calls[0].path==='/auth/v1/user');
 }
});
Deno.test('authenticated consent forwards the explicitly confirmed SiliconFlow recipient to RPC',async()=>{
 const h=harness({ready:false},async(path,b)=>{
  assert(path==='/rest/v1/rpc/assistant_action'&&b.p_action==='accept_consent');
  assert(JSON.stringify(b.p_payload)==='{"version":"siliconflow-v1","recipient":"SiliconFlow"}');
  return {accepted:true};
 });
 const response=await h.send({action:'accept_consent',version:'siliconflow-v1',recipient:'SiliconFlow'});
 assert(response.status===200&&(await response.json()).accepted===true&&h.calls.length===2);
});
Deno.test('missing provider with valid backend permits bootstrap/status and passes false gate',async()=>{
 const h=harness({ready:false},async(_,b)=>{assert(b.p_provider_ready===false);return {provider_ready:false,price:5};});
 const r=await h.send({action:'bootstrap'});assert(r.status===200);assert(h.calls.length===2);
});
Deno.test('getUser subject binding and token expiry prevent RPC',async()=>{
 for(const override of [{...claims,sub:'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'},{...claims,exp:1},{...claims,session_id:'invalid'}]){
  const h=harness({ready:false},()=>{throw Error('must not reach RPC');});const r=await h.send({action:'bootstrap'},override);assert(r.status===401&&h.calls.length===1);
 }
});
Deno.test('lost response retry returns existing state; only the holder of work generates',async()=>{
 let generated=0;let done=false;let committed=0;
 const pending={request_id:id,status:'pending'},completed={request_id:id,status:'completed',answer:'Visit Paris.'};
 const h=harness({ready:true,generate:async()=>{generated++;return 'Visit Paris.';}},async(path,b)=>{
  if(path.endsWith('assistant_finish')){assert(b.p_fence===id);if(!done){done=true;committed++;}return {request:completed,wallet:{}};}
  if(b.p_action==='submit'&&!done)return {request:pending,wallet:{},_work:{fence:id,context:[]}};
  return {request:completed,wallet:{}};
 });
 const send={action:'submit',request_id:id,conversation_id:id,question:'Paris?'};
 await h.send(send); // deliberately ignore response as if disconnected
 const retry=await h.send(send);assert((await retry.json()).request.status==='completed');assert(generated===1&&committed===1);
});
Deno.test('provider exception attempts release and invalid session result exposes no wallet',async()=>{
 let released=0;
 const h=harness({ready:true,generate:async()=>{throw Error('private provider error');}},async(path)=>{
  if(path.endsWith('assistant_finish')){released++;return {_invalid_session:true,wallet:{available:99}};}
  return {_work:{fence:id,context:[]}};
 });
 const r=await h.send({action:'submit',request_id:id,conversation_id:id,question:'Paris?'});const b=await r.json();assert(released===1&&r.status===401&&!b.wallet&&!b.request);
});
Deno.test('uncertain answer save attempts fenced release and returns curated error',async()=>{
 let finishes=0;
 const h=harness({ready:true,generate:async()=>'Visit Paris.'},async(path)=>{
  if(path.endsWith('assistant_finish')){finishes++;throw Error('save timeout');}
  return {_work:{fence:id,context:[]}};
 });
 const r=await h.send({action:'submit',request_id:id,conversation_id:id,question:'Paris?'});assert(r.status===503&&finishes===2);assert(!(await r.text()).includes('timeout'));
});
Deno.test('provider fixes China endpoint, free model, secret, timeout and minimal request options',async()=>{
 let captured;
 const reads=[],timeouts=[],originalTimeout=AbortSignal.timeout;
 AbortSignal.timeout=ms=>{timeouts.push(ms);return new AbortController().signal;};
 try{
 const svc=providerService(n=>{reads.push(n);return n==='SILICONFLOW_API_KEY'?' fixture-key ':'Pro/paid-model';},async(url,options)=>{
  captured={url,options,body:JSON.parse(options.body)};
  return new Response(JSON.stringify(completion('Plan your trip.')));
 });
 assert(svc.ready===true);
 assert(await svc.generate([],'Paris?')==='Plan your trip.');
 assert(captured.url==='https://api.siliconflow.cn/v1/chat/completions');
 const {options,body:b}=captured;
 assert(options.method==='POST'&&options.redirect==='error');
 assert(options.headers.authorization==='Bearer fixture-key'&&options.headers['content-type']==='application/json');
 assert(options.signal instanceof AbortSignal&&JSON.stringify(timeouts)==='[35000]');
 assert(JSON.stringify(reads)==='["SILICONFLOW_API_KEY"]');
 assert(b.model==='Qwen/Qwen3-8B'&&b.stream===false&&b.enable_thinking===false&&b.max_tokens===1200);
 assert(JSON.stringify(Object.keys(b).sort())==='["enable_thinking","max_tokens","messages","model","stream"]');
 assert(b.messages.length===2&&b.messages[0].role==='system'&&b.messages[1].role==='user'&&b.messages[1].content==='Paris?');
 }finally{AbortSignal.timeout=originalTimeout;}
});
Deno.test('provider sends only last six complete pairs and no profile metadata',async()=>{
 let sent;
 const svc=providerService(providerEnv,async(_,options)=>{sent=JSON.parse(options.body);return new Response(JSON.stringify(completion()));});
 await svc.generate(Array.from({length:9},(_,i)=>({question:`q${i}`,answer:`a${i}`,email:'must-not-share@example.invalid',user_id:id,location:'private-location',media:'private-media'})),'Paris?');
 assert(sent.messages.length===14);
 assert(JSON.stringify(sent.messages.slice(1,-1))===JSON.stringify([
  {role:'user',content:'q3'},{role:'assistant',content:'a3'}, {role:'user',content:'q4'},{role:'assistant',content:'a4'},
  {role:'user',content:'q5'},{role:'assistant',content:'a5'}, {role:'user',content:'q6'},{role:'assistant',content:'a6'},
  {role:'user',content:'q7'},{role:'assistant',content:'a7'}, {role:'user',content:'q8'},{role:'assistant',content:'a8'}
 ]));
 assert(!JSON.stringify(sent).includes('must-not-share')&&!JSON.stringify(sent).includes(id)&&!JSON.stringify(sent).includes('private-'));
});
Deno.test('provider drops oldest whole pairs to retain at most 16000 Unicode context characters',async()=>{
 const requests=[];
 const svc=providerService(providerEnv,async(_,options)=>{requests.push(JSON.parse(options.body));return new Response(JSON.stringify(completion()));});
 await svc.generate([{question:'old question',answer:'old answer'},{question:'🌍'.repeat(4000),answer:'🌎'.repeat(12000)}],'Paris?');
 await svc.generate([{question:'🌍'.repeat(4001),answer:'🌎'.repeat(12000)},{question:'last question',answer:'last answer'}],'Paris?');
 assert(requests[0].messages.length===4&&requests[0].messages[1].content==='🌍'.repeat(4000)&&requests[0].messages[2].content==='🌎'.repeat(12000));
 assert(JSON.stringify(requests[1].messages.slice(1,-1))==='[{"role":"user","content":"last question"},{"role":"assistant","content":"last answer"}]');
});
Deno.test('malformed context and invalid questions fail before provider HTTP',async()=>{
 let calls=0;const svc=providerService(providerEnv,async()=>{calls++;throw Error('must not fetch');});
 for(const context of [[null],[{}],[{question:'Paris?',answer:3}],[{question:3,answer:'Paris.'}]])await rejectsAsync(()=>svc.generate(context,'Paris?'));
 for(const question of ['', '  ', null, 5, '🌍'.repeat(2001)])await rejectsAsync(()=>svc.generate([],question));
 assert(calls===0);
});
Deno.test('provider HTTP errors make one attempt with no retry or paid fallback',async()=>{
 for(const status of [401,403,404,429,500,503]){
  let calls=0;
  const svc=providerService(providerEnv,async()=>{calls++;return new Response('{"error":{"message":"private upstream error"}}',{status,headers:{'retry-after':'1'}});});
  await rejectsAsync(()=>svc.generate([],'Paris?'));assert(calls===1);
 }
});
Deno.test('provider redirect and timeout errors are curated and never retried',async()=>{
 for(const error of [new TypeError('private redirect failure'),new DOMException('private timeout','TimeoutError')]){
  const optionsSeen=[];
  const svc=providerService(providerEnv,async(_,options)=>{optionsSeen.push(options);throw error;});
  await rejectsAsync(()=>svc.generate([],'Paris?'));assert(optionsSeen.length===1&&optionsSeen[0].redirect==='error');
 }
});
Deno.test('provider accepts the byte cap and rejects oversized, invalid UTF-8 or malformed JSON',async()=>{
 const base=JSON.stringify({...completion(),padding:''});
 const capped=JSON.stringify({...completion(),padding:'x'.repeat(262144-new TextEncoder().encode(base).length)});
 const good=providerService(providerEnv,async()=>new Response(capped));
 assert(await good.generate([],'Paris?')==='Visit Paris.');
 for(const body of [capped+' ',new Uint8Array([0xff]),'{broken json',null]){
  let calls=0;const svc=providerService(providerEnv,async()=>{calls++;return new Response(body);});
  await rejectsAsync(()=>svc.generate([],'Paris?'));assert(calls===1);
 }
 const multiByte=JSON.stringify({...completion(),padding:'🌍'.repeat(66000)});
 await rejectsAsync(()=>providerService(providerEnv,async()=>new Response(multiByte)).generate([],'Paris?'));
});
Deno.test('provider 429 causes one fenced release with no answer save or regeneration',async()=>{
 let upstream=0,releases=0;
 const svc=providerService(providerEnv,async()=>{upstream++;return new Response('{"error":"private quota"}',{status:429});});
 const h=harness(svc,async(path,b)=>{
  if(path.endsWith('assistant_finish')){releases++;assert(b.p_fence===id&&b.p_answer===null&&b.p_error==='generation_failed');return {request:{request_id:id,status:'failed'}};}
  if(b.p_action==='submit')return {_work:{fence:id,context:[]}};
  return {request:{request_id:id,status:'failed'},wallet:{available:10,reserved:0}};
 });
 const response=await h.send({action:'submit',request_id:id,conversation_id:id,question:'Paris?'});
 const result=await response.json();assert(response.status===200&&result.request.status==='failed'&&result.wallet.available===10&&result.wallet.reserved===0);
 assert(upstream===1&&releases===1&&!JSON.stringify(result).includes('quota'));
});
Deno.test('truncated provider output releases while reasoning metadata never reaches saved answer',async()=>{
 for(const truncated of [false,true]){
  const data=completion();data.choices[0].message.reasoning_content='private chain of thought';
  if(truncated)data.choices[0].finish_reason='length';
  const saved=[];const svc=providerService(providerEnv,async()=>new Response(JSON.stringify(data)));
  const h=harness(svc,async(path,b)=>{
   if(path.endsWith('assistant_finish')){saved.push(b);return {};}
   return b.p_action==='submit'?{_work:{fence:id,context:[]}}:{request:{status:truncated?'failed':'completed'}};
  });
  const response=await h.send({action:'submit',request_id:id,conversation_id:id,question:'Paris?'});assert(response.status===200&&saved.length===1);
  assert(saved[0].p_answer===(truncated?null:'Visit Paris.'));
  assert(saved[0].p_error===(truncated?'generation_failed':null));
  assert(!JSON.stringify(saved).includes('private chain of thought'));
 }
});
