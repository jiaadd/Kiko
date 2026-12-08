import { AppStoreServerAPIClient, SignedDataVerifier, Environment, APIException, APIError } from 'apple';
import { Buffer } from 'node:buffer';
import { ROOTS } from './roots.js';
import { validateTransaction, unavailable, invalid, UUID } from './core.js';
const BUNDLE='com.kiko.travelcommunity';
export function appleService(env, {makeVerifier,makeClient} = {}) {
 const id=env('APPLE_APP_ID');
 const ready=!!(id&&/^[1-9]\d*$/.test(id)&&Number.isSafeInteger(Number(id))&&env('APPLE_IAP_KEY_ID')&&env('APPLE_IAP_ISSUER_ID')&&env('APPLE_IAP_PRIVATE_KEY'));
 const sandbox=env('APPLE_ALLOW_SANDBOX')==='true';
 const roots=ROOTS.map(x=>Buffer.from(x,'base64'));
 const verifier=(environment)=>makeVerifier?makeVerifier(environment):new SignedDataVerifier(roots,true,environment,BUNDLE,Number(id));
 function client(environment){if(makeClient)return makeClient(environment);return new AppStoreServerAPIClient(env('APPLE_IAP_PRIVATE_KEY').replaceAll('\\n','\n'),env('APPLE_IAP_KEY_ID'),env('APPLE_IAP_ISSUER_ID'),BUNDLE,environment);}
 async function transaction(transactionId){
  if(!ready) unavailable('verification_unavailable');
  let environment=Environment.PRODUCTION, response;
  try { response=await client(environment).getTransactionInfo(transactionId); }
  catch(error){
   if(sandbox&&error instanceof APIException&&error.apiError===APIError.TRANSACTION_ID_NOT_FOUND&&error.httpStatusCode===404){
    environment=Environment.SANDBOX;
    try{response=await client(environment).getTransactionInfo(transactionId);}catch{unavailable('verification_pending');}
   }else unavailable('verification_pending');
  }
  let tx;try{tx=await verifier(environment).verifyAndDecodeTransaction(response.signedTransactionInfo);}catch{unavailable('verification_pending');}
  validateTransaction(tx,transactionId,environment);
  return tx;
 }
 async function notification(signedPayload){
  if(!ready) unavailable('verification_unavailable');
  let decoded,environment;
  // Both trust choices are fixed server config; no unsigned environment is read.
  for(const target of [Environment.PRODUCTION,...(sandbox?[Environment.SANDBOX]:[])]){
   try{decoded=await verifier(target).verifyAndDecodeNotification(signedPayload);environment=target;break;}catch{/* try explicitly enabled environment */}
  }
  // The SDK may fail on online certificate/OCSP checks. An uncertain verification
  // must remain retryable and must never acknowledge or settle the notification.
  if(!decoded) unavailable('verification_pending');
  if(!UUID.test(decoded.notificationUUID??'')||!Number.isSafeInteger(decoded.signedDate)) invalid();
  if(!['ONE_TIME_CHARGE','REFUND','REFUND_REVERSED'].includes(decoded.notificationType)) return {ignored:true};
  let tx;try{tx=await verifier(environment).verifyAndDecodeTransaction(decoded.data.signedTransactionInfo);}catch{unavailable('verification_pending');}
  validateTransaction(tx,tx.transactionId,environment);
  // Nested transaction is verified even when a current direct lookup is needed later.
  const current=await transaction(tx.transactionId);
  if(current.appAccountToken.toLowerCase()!==tx.appAccountToken.toLowerCase()||current.productId!==tx.productId||current.environment!==environment) invalid();
  // A refetch may lag a newer, already verified nested transaction. Never discard
  // that newer evidence and acknowledge while applying stale state. Retry until the
  // direct signed snapshot catches up; equal-time conflicting state also retries.
  // Revocation is derived only from verified transaction fields, never event type.
  if(current.signedDate<tx.signedDate ||
   (current.signedDate===tx.signedDate&&current.revocationDate!==tx.revocationDate)) unavailable('verification_pending');
  // A newer direct snapshot may legitimately contain a later refund/reversal.
  // SQL additionally refuses older snapshots already superseded in persistence.
  return {tx:current,notification:{uuid:decoded.notificationUUID,type:decoded.notificationType},stateTime:current.signedDate,
   revoked:current.revocationDate!==undefined};
 }
 return {ready,transaction,notification};
}
