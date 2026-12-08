import {buildMessages,decodeReply,failure} from './logic.js';
export const MODEL='Qwen/Qwen3-8B';
export function providerService(env,fetcher=fetch){
 const key=env('SILICONFLOW_API_KEY')?.trim();
 return {ready:!!key,async generate(context,question){
  if(!key)failure('generation_failed');
  const response=await fetcher('https://api.siliconflow.cn/v1/chat/completions',{method:'POST',headers:{authorization:`Bearer ${key}`,'content-type':'application/json'},body:JSON.stringify({model:MODEL,messages:buildMessages(context,question),enable_thinking:false,temperature:0.75,max_tokens:1800}),signal:AbortSignal.timeout(75000)});
  if(!response.ok||!response.body)failure('generation_failed');
  const reader=response.body.getReader();let bytes=0;const chunks=[];
  for(;;){const {done,value}=await reader.read();if(done)break;bytes+=value.length;if(bytes>131072){await reader.cancel();failure('generation_failed');}chunks.push(value);}
  const all=new Uint8Array(bytes);let at=0;for(const chunk of chunks){all.set(chunk,at);at+=chunk.length;}
  let data;try{data=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(all));}catch{failure('generation_failed');}
  const c=data?.choices?.[0];
  if(data.error||data.choices?.length!==1||c?.finish_reason!=='stop'||c?.message?.role!=='assistant'||c.message.tool_calls||c.message.function_call||c.message.refusal)failure('generation_failed');
  return decodeReply(c.message.content);
 }};
}
