// Unexecuted integration source. Use ONLY an isolated local/test project with two fresh
// fixture accounts; never point this at production. Keys/tokens are read in memory only.
// Requires COMMUNITY_TEST_URL, COMMUNITY_TEST_PUBLIC_KEY, COMMUNITY_TEST_SERVICE_KEY,
// COMMUNITY_TEST_USER_A/B, COMMUNITY_TEST_SESSION_A/B. Service RPC bypasses Edge solely
// to exercise transactions; real bytes/upload validation are covered separately above.
const get=n=>Deno.env.get(`COMMUNITY_TEST_${n}`);
const enabled=()=>['URL','PUBLIC_KEY','SERVICE_KEY','USER_A','USER_B','SESSION_A','SESSION_B'].every(n=>get(n));
function assert(value,message){if(!value)throw Error(message);}
async function rpc(action,payload={},who='A'){
 const r=await fetch(`${get('URL')}/rest/v1/rpc/community_action`,{method:'POST',headers:{apikey:get('SERVICE_KEY'),'content-type':'application/json'},body:JSON.stringify({p_user_id:get(`USER_${who}`),p_session_id:get(`SESSION_${who}`),p_action:action,p_payload:payload})});
 return {ok:r.ok,status:r.status,data:await r.json()};
}
Deno.test({name:'SQL concurrent checkin, submit, release, blocked Saved tombstone, no client RPC authority',ignore:!enabled(),fn:async()=>{
 const start=(await rpc('wallet')).data;assert(start.available===0&&start.reserved===0,'Fixture A must be fresh');
 const claims=await Promise.all([rpc('checkin'),rpc('checkin'),rpc('checkin')]);assert(claims.every(x=>x.ok),'Checkins must succeed');
 const checked=(await rpc('wallet')).data;assert(checked.available===10&&checked.claimed_today,'Exactly one UTC daily reward');
 const id=crypto.randomUUID();const manifest={id,caption:'Fixture',duration_seconds:2,width:10,height:10,video_bytes:12,cover_bytes:3};
 assert((await rpc('prepare_upload',manifest)).ok,'Prepare');
 assert((await rpc('prepare_upload',manifest)).ok,'Idempotent prepare');
 assert(!(await rpc('prepare_upload',{...manifest,width:11})).ok,'Changed manifest rejected');
 assert(!(await rpc('submit',{id})).ok,'Completion flag absent cannot reserve');
 // Trusted service attestation only: test transaction, no actual storage object required.
 const submitted=await Promise.all([rpc('submit',{id,_media_validated:true}),rpc('submit',{id,_media_validated:true})]);assert(submitted.every(x=>x.ok),'Concurrent submit');
 const reserved=(await rpc('wallet')).data;assert(reserved.available===0&&reserved.reserved===10,'Exactly one 10-diamond reservation');
 const id2=crypto.randomUUID();await rpc('prepare_upload',{...manifest,id:id2});
 const insufficient=await rpc('submit',{id:id2,_media_validated:true});assert(!insufficient.ok&&insufficient.data.message==='insufficient_balance','Insufficient balance');
 const mod=await fetch(`${get('URL')}/rest/v1/rpc/community_moderate`,{method:'POST',headers:{apikey:get('SERVICE_KEY'),'content-type':'application/json'},body:JSON.stringify({p_id:id,p_decision:'approve',p_reason:null})});assert(mod.ok,'Approve');
 assert((await rpc('save',{id,value:true},'B')).ok,'B saves published video');
 await rpc('block',{author_id:get('USER_A'),value:true},'B');
 const saved=(await rpc('saved',{},'B')).data;const tomb=saved.items.find(v=>v.id===id);assert(JSON.stringify(tomb)===JSON.stringify({id,available:false}),'Blocked Saved must be tombstone');
 assert(!(await rpc('detail',{id},'B')).ok,'Blocked detail hidden');
 await rpc('delete_video',{id});const committed=(await rpc('wallet')).data;assert(committed.available===0&&committed.reserved===0,'Published delete never refunds');
 await rpc('checkin',{},'B');const bid=crypto.randomUUID();await rpc('prepare_upload',{...manifest,id:bid},'B');await rpc('submit',{id:bid,_media_validated:true},'B');
 await Promise.all([rpc('delete_video',{id:bid},'B'),rpc('delete_video',{id:bid},'B')]);const released=(await rpc('wallet',{},'B')).data;assert(released.available===10&&released.reserved===0,'Cancel releases exactly once');
 const denied=await fetch(`${get('URL')}/rest/v1/rpc/community_action`,{method:'POST',headers:{apikey:get('PUBLIC_KEY'),'content-type':'application/json'},body:JSON.stringify({p_user_id:get('USER_A'),p_session_id:get('SESSION_A'),p_action:'wallet',p_payload:{}})});assert(!denied.ok,'Public key cannot execute privileged RPC');
}});
