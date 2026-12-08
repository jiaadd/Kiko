// Separate-session PostgreSQL regression. Only a disposable local database, two
// preexisting fixture users/live sessions and all current migrations are allowed.
// This test is intentionally ignored without explicit local fixture settings.
const env=n=>Deno.env.get(`COMMUNITY_TEST_${n}`);
const enabled=()=>['DATABASE_URL','USER_A','USER_B','SESSION_A','SESSION_B'].every(n=>env(n));
function assert(value,message){if(!value)throw Error(message);}
Deno.test({name:'Photo/video UUID collision rechecks kind after waiting on the actor wallet',ignore:!enabled(),fn:async()=>{
 assert(['localhost','127.0.0.1','[::1]'].includes(new URL(env('DATABASE_URL')).hostname),'Disposable local database required');
 const {default:postgres}=await import('npm:postgres@3.4.5');
 const db=postgres(env('DATABASE_URL'),{max:3}),admin=await db.reserve(),photo=await db.reserve(),video=await db.reserve();
 const id=crypto.randomUUID(),user=env('USER_A'),session=env('SESSION_A');let pending;
 const call=(connection,payload)=>connection`select public.community_action(${user}::uuid,${session}::uuid,'prepare_upload',${JSON.stringify(payload)}::jsonb) result`;
 try{
  await admin`select public.community_action(${user}::uuid,${session}::uuid,'wallet','{}'::jsonb)`;
  const [{pid:photoPid}]=await photo`select pg_backend_pid() pid`,[{pid:videoPid}]=await video`select pg_backend_pid() pid`;
  await photo`begin`;await video`begin`;
  await photo`set local statement_timeout='5s'`;await video`set local statement_timeout='5s'`;
  await photo`select 1 from private.wallets where user_id=${user}::uuid for update`;
  let finished=false;
  pending=call(video,{id,caption:'Competing media',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3}).then(value=>({value}),error=>({error})).then(value=>{finished=true;return value;});
  let blocked=false;
  for(let attempt=0;attempt<100&&!finished;attempt++){
   const [{waits}]=await admin`select ${photoPid}::int=any(pg_blocking_pids(${videoPid}::int)) waits`;
   if(waits){blocked=true;break;}
   await admin`select pg_sleep(0.01)`;
  }
  assert(blocked,'Video prepare must actually wait on actor wallet');
  const [prepared]=await call(photo,{id,caption:'Competing media',media_type:'image',images:[{bytes:3,width:1,height:1}]});
  assert(prepared.result.media_type==='image','Photo preparation wins the UUID while holding wallet');
  await photo`commit`;
  const result=await pending;pending=null;
  assert(result.error?.code==='P0001'&&result.error.message==='upload_conflict','Video must reject the committed photo after lock wait, never return null MP4 targets');
  await video`rollback`;
  const [{media_type,video_path}]=await admin`select media_type,video_path from public.short_videos where id=${id}::uuid`;
  assert(media_type==='image'&&video_path===null,'Winning row remains an actual image post');
 }finally{
  await photo`rollback`;if(pending)await pending;await video`rollback`;
  await admin`delete from public.short_videos where id=${id}::uuid and user_id=${user}::uuid`;
  photo.release();video.release();admin.release();await db.end();
 }
}});
