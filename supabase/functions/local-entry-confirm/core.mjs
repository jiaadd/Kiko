import {UUID,canonicalPath,commonBody,createSecurity,errorResponse,fail,fields,json,object,readBody,readText,upstream} from '../local-entry-start/security.mjs';

const STATUSES=['pending','reserved','sending','confirmed','rejected','unknown','retry_exhausted'];
// Socket order/SKU strings are checked for nonblank content, then frozen without normalization.
function originalString(value,max){return typeof value==='string'&&value.trim().length>0&&value.length<=max;}
function validOrder(body){
  return fields(body,['bundleId','appVersion','deviceNo','orderCode','productId','transactionId','payload','environment'])&&commonBody(body)&&
    originalString(body.orderCode,512)&&originalString(body.productId,255)&&typeof body.transactionId==='string'&&/^[0-9]{1,64}$/.test(body.transactionId)&&
    typeof body.payload==='string'&&body.payload.length>0&&body.payload.length<=2800000&&body.payload.length%4===0&&
    /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(body.payload)&&
    ['Sandbox','Production'].includes(body.environment);
}
function validClaim(item){
  return object(item)&&UUID.test(item.registrationId??'')&&UUID.test(item.leaseId??'')&&
    fields(item.upstream,['lg3m7f8d','g51usk3ix9','fnpwczue','jopqqh4z','z3xe7ik0y0']);
}
export function createHandler(options={}){
  const security=createSecurity(options);
  async function deliver(configuration,item){
    if(!validClaim(item))fail('entry_unavailable');
    const identity={p_registration_id:item.registrationId,p_lease_id:item.leaseId};
    const begin=await security.rpc(configuration,'local_b_relay_begin',identity);
    if(begin?.send===false)return;
    if(begin?.send!==true)fail('entry_unavailable');
    let outcome='unknown',httpStatus=null,businessCode=null;
    try{
      const response=await upstream(security.fetcher,'/v4/o2rg58vy',item.upstream);httpStatus=response.status;
      if(response.ok){
        const result=JSON.parse(await readText(response.body,65536,'upstream_invalid_response'));
        if(object(result)&&Number.isInteger(result.code)&&result.code>=-2147483648&&result.code<=2147483647){
          businessCode=result.code;outcome=result.code===0?'confirmed':'rejected';
        }
      }else{await response.body?.cancel();}
    }catch{
      // Transport errors cannot prove that upstream did not process the request.
    }
    const complete=await security.rpc(configuration,'local_b_relay_complete',{
      ...identity,p_outcome:outcome,p_http_status:httpStatus,p_business_code:businessCode,
    });
    if(complete?.recorded!==true)fail('entry_unavailable');
  }
  return async request=>{
    try{
      if(request.method!=='POST')fail('method_not_allowed');
      const path=canonicalPath(request);
      if(path==='/local-entry-confirm/dispatch'){
        const body=await readBody(request);
        if(!fields(body,['wakeToken'])||typeof body.wakeToken!=='string'||!/^[a-f0-9]{64}$/.test(body.wakeToken))fail('invalid_request');
        const configuration=security.config();
        const claim=await security.rpc(configuration,'local_b_relay_claim',{p_wake_token:body.wakeToken});
        if(!object(claim)||!Array.isArray(claim.items)||claim.items.length>5)fail('entry_unavailable');
        const results=await Promise.allSettled(claim.items.map(item=>deliver(configuration,item)));
        if(results.some(result=>result.status==='rejected'))fail('entry_unavailable');
        return json({processed:claim.items.length});
      }
      if(path!=='/local-entry-confirm')fail('not_found');
      const body=await readBody(request,3*1024*1024);
      if(!validOrder(body))fail('invalid_request');
      const {configuration,identity}=await security.authorize(request,body);
      const result=await security.rpc(configuration,'local_b_relay_accept',{
        ...identity,p_app_version:body.appVersion,p_device_no:body.deviceNo,p_order_code:body.orderCode,
        p_product_id:body.productId,p_transaction_id:body.transactionId,p_payload:body.payload,p_environment:body.environment,
      });
      if(result?.accepted!==true||!UUID.test(result.registrationId??'')||!STATUSES.includes(result.deliveryStatus)||typeof result.duplicate!=='boolean')fail('entry_unavailable');
      // This is durable receipt acceptance, never evidence that upstream credited an account.
      return json({accepted:true,registrationId:result.registrationId,deliveryStatus:result.deliveryStatus},result.duplicate?200:202);
    }catch(error){return errorResponse(error);}
  };
}
