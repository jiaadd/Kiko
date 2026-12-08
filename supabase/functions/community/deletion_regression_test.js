// UNEXECUTED regression source. Disposable localhost PostgreSQL only; privileged
// COMMUNITY_TEST_DATABASE_URL and two existing test users/live sessions required.
// Owner deletion is held uncommitted before the foreign write begins. pg_blocking_pids
// confirms the write actually waits on that owner, then COMMIT must yield 404 semantics
// and no new relation/comment/report. This is deterministic, not a sleep-based race.
const env=n=>Deno.env.get(`COMMUNITY_TEST_${n}`);
const enabled=()=>['DATABASE_URL','USER_A','USER_B','SESSION_A','SESSION_B'].every(n=>env(n));
function assert(value,message){if(!value)throw Error(message);}
Deno.test({name:'SQL deletion serializes like/save/comment/report while unavailable unsave remains possible',ignore:!enabled(),fn:async()=>{
 assert(['localhost','127.0.0.1','[::1]'].includes(new URL(env('DATABASE_URL')).hostname),'Local disposable DB required');
 const {default:postgres}=await import('npm:postgres@3.4.5');
 const db=postgres(env('DATABASE_URL'),{max:3}),admin=await db.reserve(),actor=await db.reserve(),owner=await db.reserve();
 const ids=[];let pending;
 const call=(connection,who,action,payload)=>connection`select public.community_action(${env(`USER_${who}`)}::uuid,${env(`SESSION_${who}`)}::uuid,${action},${JSON.stringify(payload)}::jsonb) as result`;
 const [{pid:actorPid}]=await actor`select pg_backend_pid() as pid`;
 const [{pid:ownerPid}]=await owner`select pg_backend_pid() as pid`;
 try {
  await call(admin,'A','wallet',{});await call(admin,'B','wallet',{});
  for(const action of ['like','save','create_comment','report']) {
   const id=crypto.randomUUID();ids.push(id);
   // Test-only published fixture. No media is signed and no wallet credit is seeded.
   await admin`insert into public.short_videos(id,user_id,caption,status,published_at,video_path,cover_path,duration_seconds,width,height,video_bytes,cover_bytes)
    values(${id}::uuid,${env('USER_B')}::uuid,'deletion fixture','published',now(),${`fixture/${id}/video.mp4`},${`fixture/${id}/cover.jpg`},2,10,10,12,3)`;
   await owner`begin`;await actor`begin`;
   await owner`set local statement_timeout='5s'`;await actor`set local statement_timeout='5s'`;
   await call(owner,'B','delete_video',{id}); // Holds status update until explicit commit.
   const payload={id,...(['like','save'].includes(action)?{value:true}:{}),...(action==='create_comment'?{comment_id:crypto.randomUUID(),body:'race fixture'}:{}),...(action==='report'?{report_id:crypto.randomUUID(),reason:'other'}:{})};
   let finished=false;
   pending=call(actor,'A',action,payload).then(value=>({value}),error=>({error})).then(result=>{finished=true;return result;});
   let blocked=false;
   for(let attempt=0;attempt<100&&!finished;attempt++) {
    const [{waits}]=await admin`select ${ownerPid}::integer = any(pg_blocking_pids(${actorPid}::integer)) as waits`;
    if(waits){blocked=true;break;}
    await admin`select pg_sleep(0.01)`;
   }
   assert(blocked,`${action} must wait for the uncommitted owner status update`);
   await owner`commit`;
   const result=await pending;pending=null;
   assert(result.error?.code==='P0001'&&result.error.message==='video_unavailable',`${action} must reject deleted video after lock wait`);
   await actor`rollback`;
   const [{total}]=await admin`select (select count(*) from public.video_likes where video_id=${id}::uuid)+(select count(*) from public.video_saves where video_id=${id}::uuid)+(select count(*) from public.video_comments where video_id=${id}::uuid)+(select count(*) from public.content_reports where video_id=${id}::uuid) as total`;
   assert(Number(total)===0,`${action} must not persist a post-deletion write`);
   // Existing unavailable Saved relations can still be removed without a share lock.
   await admin`insert into public.video_saves(user_id,video_id) values(${env('USER_A')}::uuid,${id}::uuid)`;
   const [unsaved]=await call(admin,'A','save',{id,value:false});
   assert(unsaved.result.video.available===false,'Unavailable unsave returns a tombstone');
   const [{remaining}]=await admin`select count(*) as remaining from public.video_saves where user_id=${env('USER_A')}::uuid and video_id=${id}::uuid`;
   assert(Number(remaining)===0,'Unavailable Saved relation removed');
  }
 }finally {
  await owner`rollback`;if(pending)await pending;await actor`rollback`;
  for(const id of ids)await admin`delete from public.short_videos where id=${id}::uuid`;
  actor.release();owner.release();admin.release();await db.end();
 }
}});
