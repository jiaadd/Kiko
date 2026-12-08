// UNEXECUTED. Isolated disposable LOCAL database only. Requires direct privileged
// COMMUNITY_TEST_DATABASE_URL plus the fixture IDs/sessions from integration_test.js.
// This deliberately holds both expired rows before invoking either crossed request,
// making the previous lock cycle deterministic rather than relying on timing.
const env=n=>Deno.env.get(`COMMUNITY_TEST_${n}`);
const enabled=()=>['DATABASE_URL','USER_A','USER_B','SESSION_A','SESSION_B'].every(n=>env(n));
function assert(value,message){if(!value)throw Error(message);}
Deno.test({name:'SQL crossed invisible detail/prepare with preheld expired rows does not deadlock',ignore:!enabled(),fn:async()=>{
 const host=new URL(env('DATABASE_URL')).hostname;
 assert(['localhost','127.0.0.1','[::1]'].includes(host),'Lock regression requires local disposable database');
 const {default:postgres}=await import('npm:postgres@3.4.5');
 const db=postgres(env('DATABASE_URL'),{max:3});const admin=await db.reserve(),a=await db.reserve(),b=await db.reserve();
 const va=crypto.randomUUID(),vb=crypto.randomUUID();
 const manifest=id=>({id,caption:'lock fixture',duration_seconds:2,width:10,height:10,video_bytes:12,cover_bytes:3});
 try {
  for(const [who,id] of [['A',va],['B',vb]]) {
   await admin`select public.community_action(${env(`USER_${who}`)}::uuid,${env(`SESSION_${who}`)}::uuid,'prepare_upload',${JSON.stringify(manifest(id))}::jsonb)`;
  }
  await admin`update public.short_videos set expires_at=now()-interval '1 hour' where id in (${va}::uuid,${vb}::uuid)`;
  for(const action of ['detail','prepare_upload','like','save','create_comment','report']) {
   await a`begin`;await b`begin`;
   await a`set local statement_timeout='3s'`;await b`set local statement_timeout='3s'`;
   // These are the exact locks the initial wallet+expiry pass retains.
   await a`select 1 from private.wallets where user_id=${env('USER_A')}::uuid for update`;
   await a`select 1 from public.short_videos where id=${va}::uuid for update`;
   await b`select 1 from private.wallets where user_id=${env('USER_B')}::uuid for update`;
   await b`select 1 from public.short_videos where id=${vb}::uuid for update`;
   const invoke=async(connection,who,target)=>{
    try {
     const payload=action==='prepare_upload'?manifest(target):{id:target,...(['like','save'].includes(action)?{value:true}:{}),...(action==='create_comment'?{comment_id:crypto.randomUUID(),body:'lock fixture'}:{}),...(action==='report'?{report_id:crypto.randomUUID(),reason:'other'}:{})};
     await connection`select public.community_action(${env(`USER_${who}`)}::uuid,${env(`SESSION_${who}`)}::uuid,${action},${JSON.stringify(payload)}::jsonb)`;
     return null;
    }catch(error){return {code:error.code,message:error.message};}
   };
   const outcomes=await Promise.all([invoke(a,'A',vb),invoke(b,'B',va)]);
   await a`rollback`;await b`rollback`;
   for(const result of outcomes)assert(result?.code==='P0001'&&result.message===(action==='prepare_upload'?'forbidden':'video_unavailable'),'Expected visibility/ownership error, never deadlock40P01 or timeout57014');
  }
 }finally {
  await a`rollback`;await b`rollback`;
  await admin`delete from public.short_videos where id in (${va}::uuid,${vb}::uuid)`;
  a.release();b.release();admin.release();await db.end();
 }
}});
