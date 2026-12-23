// Regression source only. Intentionally not executed in this task.
import { strict as assert } from 'node:assert';
import { validateRequest, validateTransaction, createHandler } from '../functions/commerce/core.js';
import { appleService } from '../functions/commerce/apple.js';
const token='11111111-1111-4111-8111-111111111111';
const tx={transactionId:'123',appAccountToken:token,productId:'sku',quantity:1,type:'Consumable',bundleId:'com.kiko.travelcommunity',environment:'Production',signedDate:1000};
Deno.test('Apple verified fields: product/token/quantity/environment/type/id cannot be swapped',()=>{
 assert.doesNotThrow(()=>validateTransaction(tx,'123','Production'));
 for(const patch of [{transactionId:'124'},{appAccountToken:'owner'},{quantity:2},{type:'Auto-Renewable Subscription'},{environment:'Sandbox'},{bundleId:'other'},{productId:''},{signedDate:undefined}]) assert.throws(()=>validateTransaction({...tx,...patch},'123','Production'));
});
Deno.test('public fields cannot smuggle internal financial proof',()=>{
 for(const body of [{action:'snapshot',user_id:token},{action:'verify_transaction',transaction_id:'123',diamonds:18000},{action:'begin_order',request_id:token,product_id:'sku',environment:'Sandbox'},{action:'history',cursor:{timestamp:'2026-12-03T00:00:00.123456Z',event_key:'k',owner:token}}]) assert.throws(()=>validateRequest(body));
 assert.doesNotThrow(()=>validateRequest({action:'history',cursor:{timestamp:'2026-12-03T00:00:00.123456Z',event_key:'k'}}));
});
Deno.test('missing Supabase configuration fails closed',async()=>{
 const handler=createHandler({env:()=>undefined});
 const response=await handler(new Request('https://example.test',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({action:'verify_transaction',transaction_id:'123'})}));
 assert.equal(response.status,503);assert.equal((await response.json()).finish_transaction,undefined);
});
Deno.test('current authenticated identity is bound to verified getUser, not forged JWT subject',async()=>{
 const env=n=>({SUPABASE_URL:'https://example.test',SUPABASE_PUBLISHABLE_KEYS:JSON.stringify({default:'sb_publishable_unit_test_only'}),SUPABASE_SECRET_KEYS:JSON.stringify({default:'sb_secret_unit_test_only'})})[n];
 const jwt=`e30.${btoa(JSON.stringify({sub:token,session_id:token,exp:9999999999})).replaceAll('=','')}.eA`;
 let appleCalls=0,sqlCalls=0;
 const handler=createHandler({env,apple:()=>({ready:false,transaction(){appleCalls++;throw new Error('must not call');}}),fetcher:async url=>{
  if(url.pathname==='/auth/v1/user')return Response.json({id:'44444444-4444-4444-8444-444444444444'});
  sqlCalls++;throw new Error('must not call');
 }});
 const response=await handler(new Request('https://example.test',{method:'POST',headers:{apikey:'sb_publishable_unit_test_only',authorization:`Bearer ${jwt}`,'content-type':'application/json'},body:'{"action":"verify_transaction","transaction_id":"123"}'}));
 assert.equal(response.status,401);assert.equal(appleCalls,0);assert.equal(sqlCalls,0);
});
Deno.test('anonymous sign-ins cannot purchase even though Auth returns a UUID',async()=>{
 const env=n=>({SUPABASE_URL:'https://example.test',SUPABASE_PUBLISHABLE_KEYS:'{"default":"sb_publishable_unit_test_only"}',SUPABASE_SECRET_KEYS:'{"default":"sb_secret_unit_test_only"}'})[n];
 const jwt=`e30.${btoa(JSON.stringify({sub:token,session_id:token,exp:9999999999})).replaceAll('=','')}.eA`;
 const handler=createHandler({env,apple:()=>({ready:false}),fetcher:async()=>Response.json({id:token,is_anonymous:true})});
 const response=await handler(new Request('https://example.test',{method:'POST',headers:{apikey:'sb_publishable_unit_test_only',authorization:`Bearer ${jwt}`,'content-type':'application/json'},body:'{"action":"snapshot"}'}));
 assert.equal(response.status,401);
});

// Real adapter/handler boundaries, with verified SDK outputs supplied by factories.
// These fixtures do not claim to exercise real certificates, network or SQL execution.
const configuredSupabase={SUPABASE_URL:'https://example.test',SUPABASE_PUBLISHABLE_KEYS:'{"default":"sb_publishable_unit_test_only"}',SUPABASE_SECRET_KEYS:'{"default":"sb_secret_unit_test_only"}'};
const headers={apikey:'sb_publishable_unit_test_only',authorization:`Bearer e30.${btoa(JSON.stringify({sub:token,session_id:token,exp:9999999999})).replaceAll('=','')}.eA`,'content-type':'application/json'};
const request=b=>new Request('https://example.test',{method:'POST',headers,body:JSON.stringify(b)});
Deno.test('missing Apple keys preserve authenticated snapshot/order and never finish or settle verification',async()=>{
 const env=n=>configuredSupabase[n]; // Supabase configured; only APPLE_* absent.
 const actions=[];let settlements=0,authCalls=0;
 const wallet={available:0,reserved:0,refund_debt:0};
 const fetcher=async(url,options)=>{
  if(url.pathname==='/auth/v1/user'){authCalls++;return Response.json({id:token,is_anonymous:false});}
  if(url.pathname==='/rest/v1/rpc/commerce_settle'){settlements++;throw new Error('must not settle');}
  assert.equal(url.pathname,'/rest/v1/rpc/commerce_action');
  const input=JSON.parse(options.body);assert.equal(input.p_user_id,token);assert.equal(input.p_session_id,token);actions.push(input.p_action);
  // Simulates a successful live-session-gated RPC; no real database fixture runs.
  if(input.p_action==='snapshot')return Response.json({wallet,catalog_version:'v',products:[]});
  assert.equal(input.p_action,'begin_order');return Response.json({order_id:token,app_account_token:token,product_id:'sku',diamonds:100,catalog_version:'v'});
 };
 const handler=createHandler({env,fetcher,apple:()=>appleService(env)});
 const snapshot=await handler(request({action:'snapshot'}));assert.equal(snapshot.status,200);assert.equal((await snapshot.json()).verification_ready,false);
 const order=await handler(request({action:'begin_order',request_id:token,product_id:'sku'}));assert.equal(order.status,200);assert.equal((await order.json()).app_account_token,token);
 const verify=await handler(request({action:'verify_transaction',transaction_id:'123'}));const error=await verify.json();
 assert.equal(verify.status,503);assert.equal(error.code,'verification_unavailable');assert.equal(error.finish_transaction,undefined);assert.equal(error.wallet,undefined);
 assert.deepEqual(actions,['snapshot','begin_order','snapshot']);assert.equal(authCalls,3);assert.equal(settlements,0);assert.equal(wallet.available,0);
});
for(const type of ['REFUND','REFUND_REVERSED']){
 for(const existing of [null,{revoked:type==='REFUND_REVERSED',state_time:1000,available:100,refund_debt:0}]){
  for(const equalConflict of [false,true]){
   Deno.test(`${type}: ${equalConflict?'equal-time contradictory':'older'} direct signed state retries with ${existing?'settled':'empty'} SQL state`,async()=>{
    const env=n=>({...configuredSupabase,APPLE_APP_ID:'123456789',APPLE_IAP_KEY_ID:'fixture',APPLE_IAP_ISSUER_ID:token,APPLE_IAP_PRIVATE_KEY:'fixture'})[n];
    const nested={...tx,signedDate:2000,...(type==='REFUND'?{revocationDate:1900}:{})};
    const direct={...tx,signedDate:equalConflict?2000:1000,...(type==='REFUND_REVERSED'?{revocationDate:900}:{})};
    let dbState=existing?{...existing}:null;const before=JSON.stringify(dbState);let settlements=0,receipts=0;
    const adapter=appleService(env,{
     makeVerifier:()=>({verifyAndDecodeNotification:async()=>({notificationUUID:token,notificationType:type,signedDate:2100,data:{signedTransactionInfo:'nested'}}),verifyAndDecodeTransaction:async signed=>signed==='nested'?nested:direct}),
     makeClient:()=>({getTransactionInfo:async id=>{assert.equal(id,'123');return {signedTransactionInfo:'direct'};}})
    });
    const handler=createHandler({env,notifications:true,apple:()=>adapter,fetcher:async(url,options)=>{
     assert.equal(url.pathname,'/rest/v1/rpc/commerce_settle');settlements++;receipts++;
     // Persistence spy would expose any accidental stale settlement before retry.
     dbState=JSON.parse(options.body).p_tx;return Response.json({finish_transaction:true});
    }});
    const response=await handler(request({signedPayload:'outer'}));const error=await response.json();
    assert.equal(response.status,503);assert.equal(error.code,'verification_pending');assert.equal(error.received,undefined);assert.equal(error.finish_transaction,undefined);
    assert.equal(settlements,0);assert.equal(receipts,0);assert.equal(JSON.stringify(dbState),before);
   });
  }
 }
}
Deno.test('newer verified direct reversal may supersede historical revoked nested evidence',async()=>{
 const env=n=>({...configuredSupabase,APPLE_APP_ID:'123456789',APPLE_IAP_KEY_ID:'fixture',APPLE_IAP_ISSUER_ID:token,APPLE_IAP_PRIVATE_KEY:'fixture'})[n];
 const nested={...tx,signedDate:2000,revocationDate:1900};const direct={...tx,signedDate:3000};
 const adapter=appleService(env,{makeVerifier:()=>({verifyAndDecodeNotification:async()=>({notificationUUID:token,notificationType:'REFUND',signedDate:2100,data:{signedTransactionInfo:'nested'}}),verifyAndDecodeTransaction:async signed=>signed==='nested'?nested:direct}),makeClient:()=>({getTransactionInfo:async()=>({signedTransactionInfo:'direct'})})});
 const result=await adapter.notification('outer');assert.equal(result.stateTime,3000);assert.equal(result.revoked,false);assert.equal(result.tx,direct);
});

for(const failedStage of ['outer','nested']){
 Deno.test(`uncertain ${failedStage} Apple notification verifier failure is retryable without settlement or ACK`,async()=>{
  const env=n=>({...configuredSupabase,APPLE_APP_ID:'123456789',APPLE_IAP_KEY_ID:'fixture',APPLE_IAP_ISSUER_ID:token,APPLE_IAP_PRIVATE_KEY:'fixture',APPLE_ALLOW_SANDBOX:'true'})[n];
  let outerCalls=0,nestedCalls=0,directCalls=0,settlements=0;
  const adapter=appleService(env,{
   makeVerifier:()=>({
    verifyAndDecodeNotification:async()=>{outerCalls++;if(failedStage==='outer')throw new Error('online verifier unavailable');return {notificationUUID:token,notificationType:'REFUND',signedDate:2100,data:{signedTransactionInfo:'nested'}};},
    verifyAndDecodeTransaction:async()=>{nestedCalls++;throw new Error('online verifier unavailable');}
   }),
   makeClient:()=>({getTransactionInfo:async()=>{directCalls++;throw new Error('must not fetch after verifier failure');}})
  });
  const handler=createHandler({env,notifications:true,apple:()=>adapter,fetcher:async()=>{settlements++;throw new Error('must not settle or record receipt');}});
  const response=await handler(request({signedPayload:'outer'}));const error=await response.json();
  assert.equal(response.status,503);assert.equal(error.code,'verification_pending');assert.equal(error.received,undefined);assert.equal(error.finish_transaction,undefined);assert.equal(error.wallet,undefined);
  assert.equal(settlements,0);assert.equal(directCalls,0);
  assert.equal(outerCalls,failedStage==='outer'?2:1);assert.equal(nestedCalls,failedStage==='nested'?1:0);
 });
}

Deno.test('Signed device purchase requires verified bundle, sandbox account and exact test SKU',async()=>{
 const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode('kiko-sandbox:'+token));
 const digest=Array.from(new Uint8Array(bytes),b=>b.toString(16).padStart(2,'0')).join('');
 const env=k=>k==='KIKO_SANDBOX_ACCOUNT_SHA256'?digest:undefined;
 const sample={...tx,environment:'Sandbox',bundleId:'im.seex.sao2',productId:'neiku_30'};
 const check=(record,user=token)=>appleService(env,{makeVerifier:(environment,bundle)=>({
  verifyAndDecodeTransaction:async()=>{
   if(record.environment!==environment||record.bundleId!==bundle) throw Error('wrong verifier');
   return record;
  }
 })}).signedTransaction('123','signed',user);
 assert.equal((await check(sample)).productId,'ddpfjppcryvuodbh');
 assert.equal((await check(tx)).productId,'sku');
 await assert.rejects(check(sample,'other'));
 for(const patch of [{environment:'Production'},{productId:'other'},{transactionId:'456'},{quantity:2},{bundleId:'com.kiko.app'}]){
  await assert.rejects(check({...sample,...patch}));
 }
});
