// SOURCE ONLY; anonymous denials. Never runs a valid request/wake or job action.
import {execFileSync} from 'node:child_process';
const plist=new URL('../Kiko/Resources/AppConfiguration.plist',import.meta.url);
const read=name=>execFileSync('/usr/bin/plutil',['-extract',name,'raw','-o','-',plist.pathname],{encoding:'utf8'}).trim();
const base=read('SUPABASE_URL'),key=read('SUPABASE_PUBLIC_KEY');
if(base!=='https://dmbxaalmrqnypjprlwbx.supabase.co')throw new Error('Unexpected project');
const results=[];
async function deny(name,path,body,status,code,headers={},method='POST'){
 const r=await fetch(base+path,{method,headers:{apikey:key,'content-type':'application/json',...headers},...(method==='GET'?{}:{body:typeof body==='string'?body:JSON.stringify(body)}),signal:AbortSignal.timeout(20000)});
 const b=await r.json();const passed=(Array.isArray(status)?status.includes(r.status):r.status===status)&&b.code===code;
 results.push({name,status:r.status,code:b.code,passed});if(!passed)throw new Error(`Boundary failed: ${name}`);
}
const user='/functions/v1/account-deletion',worker='/functions/v1/account-deletion-worker';
await deny('method',user,null,405,'method_not_allowed',{},'GET');
await deny('key',user,{action:'status'},401,'invalid_api_key',{apikey:''});
await deny('session',user,{action:'status'},401,'invalid_session');
await deny('owner_injection_before_body',user,{action:'status',owner_id:'00000000-0000-0000-0000-000000000000'},401,'invalid_session');
await deny('malformed_body_before_auth',user,'{',401,'invalid_session');
await deny('worker_method',worker,null,405,'method_not_allowed',{},'GET');
await deny('worker_malformed',worker,{token:'invalid'},403,'invalid_wake');
await deny('worker_unknown',worker,{token:'0'.repeat(64)},403,'invalid_wake');
const id='00000000-0000-0000-0000-000000000000';
for(const [rpc,payload] of Object.entries({account_deletion_action:{p_user_id:id,p_session_id:id,p_action:'status',p_payload:{}},account_deletion_pending:{p_user_id:id},account_deletion_claim:{p_token:'0'.repeat(64)},account_deletion_step:{p_request_id:id,p_lease_token:id,p_action:'manifest',p_payload:{}}}))await deny(rpc,'/rest/v1/rpc/'+rpc,payload,[401,403],'42501');
console.log(JSON.stringify({scope:'anonymous denials only; no positive deletion/worker/provider acceptance',results},null,2));
