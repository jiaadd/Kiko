import {test} from 'node:test';
import assert from 'node:assert/strict';
import {providerService,MODEL} from './provider.js';
const env=n=>n==='SILICONFLOW_API_KEY'?'ephemeral-test-key':undefined;
const output=(content,finish_reason='stop')=>({choices:[{finish_reason,message:{role:'assistant',content}}]});
test('only the configured text provider receives authorized context, never audio',async()=>{
 let sent;const service=providerService(env,async(url,options)=>{assert.equal(url,'https://api.siliconflow.cn/v1/chat/completions');sent=JSON.parse(options.body);return Response.json(output('{"reply":"Hello there!","memories":[]}'));});
 const result=await service.generate({role:{name:'Luna',age:28},settings:{display_name:'Alex',memory_enabled:false},memories:['discarded fact']},'Hi');
 assert.equal(result.reply,'Hello there!');assert.equal(sent.model,MODEL);assert.equal(sent.enable_thinking,false);assert.equal(sent.audio,undefined);assert.ok(!JSON.stringify(sent).includes('discarded fact'));
});
test('truncation, tool output, refusal, malformed JSON and empty replies fail without a billable result',async()=>{
 const invalid=[output('partial','length'),{choices:[{finish_reason:'stop',message:{role:'assistant',content:'x',tool_calls:[]}}]},output('{"reply":'),output(''),{choices:[{finish_reason:'stop',message:{role:'assistant',content:'',refusal:'refused'}}]}];
 for(const value of invalid){const service=providerService(env,async()=>Response.json(value));await assert.rejects(service.generate({},'Hello'),e=>e.code==='generation_failed');}
});
test('provider HTTP failure and missing secret cannot return a chargeable reply',async()=>{
 const failed=providerService(env,async()=>Response.json({error:'unavailable'},{status:503}));await assert.rejects(failed.generate({},'Hello'),e=>e.code==='generation_failed');
 const missing=providerService(()=>undefined,async()=>{throw Error('must not call');});assert.equal(missing.ready,false);await assert.rejects(missing.generate({},'Hello'),e=>e.code==='generation_failed');
});
