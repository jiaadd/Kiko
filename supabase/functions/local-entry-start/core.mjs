import {HEADERS,canonicalPath,commonBody,createSecurity,errorResponse,fail,fields,json,object,readBody,readText,textField,upstream} from './security.mjs';

function address(value,protocol){
  if(typeof value!=='string'||value!==value.trim())return false;
  try{const url=new URL(value);return url.protocol===protocol&&!!url.hostname&&!url.username&&!url.password&&!url.hash;}catch{return false;}
}
export function createHandler(options={}){
  const security=createSecurity(options);
  return async request=>{
    try{
      if(request.method!=='POST')fail('method_not_allowed');
      if(canonicalPath(request)!=='/local-entry-start')fail('not_found');
      const body=await readBody(request);
      if(!fields(body,['bundleId','appVersion','deviceNo'])||!commonBody(body))fail('invalid_request');
      const {variant}=await security.authorize(request,body,true);
      if(variant==='a')return json({code:0,data:{vsawn76f:'https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community'}});
      let response;
      try{response=await upstream(security.fetcher,'/v4/gj2ao57p/qjal7lga0',{
        lg3m7f8d:body.appVersion,g51usk3ix9:body.deviceNo,mt57f5gx:2,
      });}catch{fail('upstream_unavailable');}
      if(!response.ok)fail('upstream_unavailable');
      const raw=await readText(response.body,2*1024*1024,'upstream_invalid_response');
      let result;try{result=JSON.parse(raw);}catch{fail('upstream_invalid_response');}
      if(!object(result)||!Number.isInteger(result.code))fail('upstream_invalid_response');
      if(result.code!==0)fail('upstream_rejected');
      if(!object(result.data))fail('upstream_invalid_response');
      if(result.data.vsawn76f!=='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community'&&
        (!textField(result.data.jjgktc1ku,1024)||!address(result.data.scgbca9e70,'wss:')))fail('upstream_invalid_response');
      // Optional support values stay raw; the client decides whether a value is usable HTTPS.
      // Return original bytes, including fields/numeric precision not owned by this relay.
      return new Response(raw,{status:200,headers:HEADERS});
    }catch(error){return errorResponse(error);}
  };
}
