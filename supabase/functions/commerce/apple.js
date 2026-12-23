import { AppStoreServerAPIClient, SignedDataVerifier, Environment, APIException, APIError } from 'apple';
import rsa from 'npm:jsrsasign@11.1.5';
import { Buffer } from 'node:buffer';
import { ROOTS } from './roots.js';
import { validateTransaction, unavailable, invalid, UUID } from './core.js';
const BUNDLE='com.kiko.travelcommunity';
// Supabase Edge lacks some node:crypto X509 methods. Retain the Apple
// library's payload, bundle and environment checks. Only handle the explicit
// runtime "not implemented" error. Never retry a rejected signature here.
class EdgeVerifier extends SignedDataVerifier {
 async verifyJWT(jwt,validator,dateExtractor){
  try{return await super.verifyJWT(jwt,validator,dateExtractor);}
  catch(e){if(e?.cause?.code!=='ERR_NOT_IMPLEMENTED')throw e;}
  const parts=jwt.split('.');
  if(parts.length!==3) invalid();
  const parse=part=>JSON.parse(Buffer.from(part,'base64url').toString('utf8'));
  const header=parse(parts[0]);
  if(header.alg!=='ES256'||header.crit||!Array.isArray(header.x5c)||header.x5c.length!==3) invalid();
  const cert=der=>{
   const x=new rsa.X509();
   x.readCertHex(Buffer.from(der,'base64').toString('hex'));
   return x;
  };
  const [leaf,issuer]=header.x5c.slice(0,2).map(cert);
  const root=ROOTS.map(cert).find(x=>x.getSubjectHex()===issuer.getIssuerHex() &&
   issuer.verifySignature(x.getPublicKey()));
  if(!root || !issuer.getExtBasicConstraints()?.cA || leaf.getExtBasicConstraints()?.cA ||
     !issuer.getExtInfo('1.2.840.113635.100.6.2.1') || !leaf.getExtInfo('1.2.840.113635.100.6.11.1') ||
     leaf.getIssuerHex()!==issuer.getSubjectHex() || !leaf.verifySignature(issuer.getPublicKey())) invalid();
  const now=Date.now();
  for(const x of [leaf,issuer,root]){
   const start=rsa.zulutodate(x.getNotBefore()).getTime(),end=rsa.zulutodate(x.getNotAfter()).getTime();
   if(!(start<=now && now<=end)) invalid();
  }
  if(!rsa.KJUR.jws.JWS.verify(jwt,leaf.getPublicKey(),['ES256'])) invalid();
  const payload=parse(parts[1]);
  if(!validator.validate(payload)||!Number.isSafeInteger(payload.signedDate)||payload.signedDate>now+60000) invalid();
  return payload;
 }
}
export function appleService(env, {makeVerifier,makeClient} = {}) {
 const id=env('APPLE_APP_ID') || '6844414912';
 const ready=!!(id&&/^[1-9]\d*$/.test(id)&&Number.isSafeInteger(Number(id))&&env('APPLE_IAP_KEY_ID')&&env('APPLE_IAP_ISSUER_ID')&&env('APPLE_IAP_PRIVATE_KEY'));
 const sandbox=env('APPLE_ALLOW_SANDBOX')==='true';
 const roots=ROOTS.map(x=>Buffer.from(x,'base64'));
 const verifier=(environment)=>makeVerifier?makeVerifier(environment):new EdgeVerifier(roots,true,environment,BUNDLE,Number(id));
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
 async function signedTransaction(transactionId,jws,userId){
  // Only Apple-verified data determines the bundle, product and order.
  const targets=[[Environment.PRODUCTION,BUNDLE]];
  if(sandbox) targets.push([Environment.SANDBOX,BUNDLE]);
  const allowed=env('KIKO_SANDBOX_ACCOUNT_SHA256');
  if(allowed){
   const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode('kiko-sandbox:'+userId));
   const digest=Array.from(new Uint8Array(bytes),b=>b.toString(16).padStart(2,'0')).join('');
   if(digest===allowed) targets.push([Environment.SANDBOX,'im.seex.sao2']);
  }
  for(const [environment,bundle] of targets){
   let tx;
   try{
    const checker=makeVerifier?makeVerifier(environment,bundle):
     new EdgeVerifier(roots,true,environment,bundle,bundle===BUNDLE?6844414912:undefined);
    tx=await checker.verifyAndDecodeTransaction(jws);
   }catch(error){
    if(error?.status!==3 && error?.status!==4) console.warn('wallet_jws_check',error?.status??'verification_error');
    continue;
   }
   validateTransaction(tx,transactionId,environment,bundle);
   if(bundle!==BUNDLE){
    if(environment!==Environment.SANDBOX||tx.productId!=='neiku_30') invalid();
    return {...tx,productId:'ddpfjppcryvuodbh'};
   }
   // Prefer Apple's current refund state when the server API is configured.
   if(ready){
    const current=await transaction(transactionId);
    if(current.environment!==environment || current.productId!==tx.productId ||
       current.appAccountToken.toLowerCase()!==tx.appAccountToken.toLowerCase()) invalid();
    if(current.signedDate<tx.signedDate) unavailable('verification_pending');
    return current;
   }
   return tx;
  }
  unavailable('verification_pending');
 }
 async function notification(signedPayload){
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
  const current=ready ? await transaction(tx.transactionId) : tx;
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
 return {ready,transaction,signedTransaction,notification};
}
