// Isolated PostgreSQL regression. No network, cloud data, credentials or real accounts.
// node supabase/tests/social_feedback_test.mjs /absolute/path/to/pglite/dist/index.js
import {readFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.argv[2]?pathToFileURL(process.argv[2]).href:'@electric-sql/pglite');
const db=new PGlite();
const source=name=>readFile(new URL(`../migrations/${name}`,import.meta.url),'utf8');
const ids=[1,2,3,4,5].map(n=>`10000000-0000-4000-8000-00000000000${n}`);
const sessions=[1,2,3,4,5].map(n=>`20000000-0000-4000-8000-00000000000${n}`);
const [a,b,c,d]=ids,[sa,sb,sc,sd]=sessions;
const action=async(u,s,name,payload={})=>{
 await db.exec('savepoint api_call');
 try{const result=(await db.query('select public.social_action($1::uuid,$2::uuid,$3,$4::jsonb) result',[u,s,name,JSON.stringify(payload)])).rows[0].result;await db.exec('release savepoint api_call');return result;}
 catch(error){await db.exec('rollback to savepoint api_call;release savepoint api_call');throw error;}
};
const follow=(u,s,peer,value=true)=>action(u,s,'follow',{author_id:peer,value});
const mutual=async()=>{await follow(a,sa,b);await follow(b,sb,a);};
const remark=(u,s,peer,text)=>action(u,s,'friend_remark_update',{author_id:peer,remark:text});
let passed=0,failed=0;
async function check(label,fn){await db.exec('begin');try{await fn();passed++;console.log(`PASS ${label}`);}catch(error){failed++;console.error(`FAIL ${label}: ${error.message}`);}finally{await db.exec('rollback');}}
try{
 await db.exec(`
 create role anon;create role authenticated;create role service_role;
 create schema private;create schema auth;create schema storage;
 create table auth.users(id uuid primary key,deleted_at timestamptz,banned_until timestamptz);
 create table auth.sessions(id uuid primary key,user_id uuid references auth.users on delete cascade,not_after timestamptz);
 create function auth.uid() returns uuid language sql as $$ select null::uuid $$;
 create function auth.jwt() returns jsonb language sql as $$ select '{}'::jsonb $$;
 create table public.profiles(id uuid primary key references auth.users on delete cascade,display_name text not null,avatar_url text);
 create table public.user_follows(user_id uuid references public.profiles on delete cascade,author_id uuid references public.profiles on delete cascade,primary key(user_id,author_id));
 create table public.user_blocks(user_id uuid references public.profiles on delete cascade,author_id uuid references public.profiles on delete cascade,primary key(user_id,author_id));
 create table public.short_videos(id uuid primary key,user_id uuid references public.profiles on delete cascade,status text,published_at timestamptz);
 create table public.video_likes(user_id uuid references public.profiles on delete cascade,video_id uuid references public.short_videos on delete cascade,primary key(user_id,video_id));
 create table public.video_comments(id uuid primary key,user_id uuid references public.profiles on delete cascade,video_id uuid references public.short_videos on delete cascade,deleted_at timestamptz);
 create table private.wallets(user_id uuid primary key references public.profiles on delete cascade);
 create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
 create function private.community_blocked(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$select exists(select 1 from public.user_blocks where (user_id=a and author_id=b) or (user_id=b and author_id=a))$$;
 create function public.community_action(uuid,uuid,text,jsonb) returns jsonb language sql as $$select '{}'::jsonb$$;
 create function private.community_video(u uuid,v public.short_videos) returns jsonb language sql stable as $$select jsonb_build_object('id',v.id)$$;
 `);
 await db.exec((await source('20261203030026_social_messages.sql')).replace(/^alter publication supabase_realtime add table public.social_events;$/m,''));
 // Load the real deleted-peer projection/dispatch wrapper; account jobs/cron are outside this harness.
 const deletion=await source('20261203082036_account_deletion.sql');
 await db.exec(deletion.slice(deletion.indexOf('-- Keep the peer\'s own history'),deletion.indexOf('-- Legacy bodies are retained')));
 await db.exec('revoke all on function public.social_action(uuid,uuid,text,jsonb) from public,anon,authenticated; grant execute on function public.social_action(uuid,uuid,text,jsonb) to service_role;');
 await db.exec(await source('20261203113723_social_typed_row_reads.sql'));
 if(process.env.KIKO_SOCIAL_FEEDBACK_BASELINE!=='1')await db.exec(await source('20261204061841_social_feedback_friends_and_reads.sql'));
 for(let i=0;i<ids.length;i++){
  await db.query('insert into auth.users(id) values($1::uuid)',[ids[i]]);
  await db.query('insert into public.profiles(id,display_name) values($1::uuid,$2)',[ids[i],`Public ${i+1}`]);
  await db.query('insert into auth.sessions(id,user_id) values($1::uuid,$2::uuid)',[sessions[i],ids[i]]);
 }
 await check('friends contains mutual follows only and pages by pair formation time',async()=>{
  await mutual();await follow(a,sa,c);await follow(d,sd,a);await follow(a,sa,d);
  // Tie formation times to exercise UUID cursor boundary, independent of wall-clock ordering.
  await db.query('update public.user_follows set created_at=$1',[new Date('2026-12-04T00:00:00Z').toISOString()]);
  const page=await action(a,sa,'friends',{limit:1});assert.deepEqual(page.items.map(x=>x.id),[d]);assert.equal(page.items[0].is_friend,true);assert.ok(page.next_cursor);
  const next=await action(a,sa,'friends',{limit:1,cursor:page.next_cursor});assert.deepEqual(next.items.map(x=>x.id),[b]);assert.equal(next.next_cursor,null);
 });
 await check('owner remark persists separately, edits and clears without public-name mutation',async()=>{
  await mutual();const set=await remark(a,sa,b,'  Trip buddy  ');assert.equal(set.profile.remark,'Trip buddy');assert.equal(set.profile.display_name,'Public 2');
  assert.equal((await action(a,sa,'profile',{author_id:b})).profile.remark,'Trip buddy');
  assert.equal((await remark(a,sa,b,'Kyoto friend')).profile.remark,'Kyoto friend');
  assert.equal((await remark(a,sa,b,'')).profile.remark,null);
  assert.equal((await db.query('select display_name from public.profiles where id=$1::uuid',[b])).rows[0].display_name,'Public 2');
 });
 await check('third-party and peer viewers never receive the owner private remark',async()=>{
  await mutual();await remark(a,sa,b,'Only owner A knows');await follow(c,sc,b);await follow(b,sb,c);await remark(c,sc,b,'Only owner C knows');
  assert.equal((await action(c,sc,'profile',{author_id:b})).profile.remark,'Only owner C knows');
  assert.equal((await action(b,sb,'profile',{author_id:b})).profile.remark,null);
  assert.equal((await action(d,sd,'profile',{author_id:b})).profile.remark,null);
  assert.equal((await action(a,sa,'profile',{author_id:b})).profile.remark,'Only owner A knows');
 });
 await check('all person projections use the current viewer remark',async()=>{
  await mutual();await remark(a,sa,b,'My private buddy');
  const people=await action(a,sa,'friends');assert.equal(people.items[0].remark,'My private buddy');
  for(const list of ['following','followers'])assert.equal((await action(a,sa,list,{author_id:a})).items.find(x=>x.id===b).remark,'My private buddy');
  const convo=(await action(a,sa,'conversation_open',{author_id:b})).conversation;
  assert.equal(convo.peer.remark,'My private buddy');
  assert.equal((await action(a,sa,'conversations')).items.find(x=>x.id===convo.id).peer.remark,'My private buddy');
  assert.equal((await action(a,sa,'messages',{conversation_id:convo.id})).conversation.peer.remark,'My private buddy');
  assert.equal((await action(a,sa,'notifications')).items.find(x=>x.actor.id===b).actor.remark,'My private buddy');
 });
 await check('remark updates hint only the owner and duplicate values emit no event',async()=>{
  await mutual();await db.exec('delete from public.social_events');await remark(a,sa,b,'Private');
  assert.deepEqual((await db.query('select user_id,kind from public.social_events')).rows,[{user_id:a,kind:'social'}]);
  await remark(a,sa,b,'Private');assert.equal((await db.query('select count(*)::int n from public.social_events')).rows[0].n,1);
 });
 await check('one-way follows and self remarks are rejected without writing',async()=>{
  await follow(a,sa,b);
  await assert.rejects(remark(a,sa,b,'No mutual'),/forbidden/);
  await assert.rejects(remark(a,sa,a,'Self'),/invalid_input/);
  assert.equal((await db.query('select count(*)::int n from private.friend_remarks')).rows[0].n,0);
 });
 await check('SQL bounds and control validation match the Edge contract',async()=>{
  await mutual();for(const text of ['x'.repeat(41),'A\nB','A\u0085B'])await assert.rejects(remark(a,sa,b,text),/invalid_input/);
  assert.equal((await remark(a,sa,b,'🙂'.repeat(40))).profile.remark,'🙂'.repeat(40));
  await assert.rejects(action(a,sa,'friend_remark_update',{author_id:b}),/invalid_input/);
  await assert.rejects(action(a,sa,'friends',{limit:0}),/invalid_input/);
 });
 await check('unfollow removes both private remarks and never resurrects them on refollow',async()=>{
  await mutual();await remark(a,sa,b,'A secret');await remark(b,sb,a,'B secret');await follow(b,sb,a,false);
  assert.equal((await action(a,sa,'profile',{author_id:b})).profile.is_friend,false);
  assert.equal((await db.query('select count(*)::int n from private.friend_remarks')).rows[0].n,0);
  await follow(b,sb,a);assert.equal((await action(a,sa,'profile',{author_id:b})).profile.remark,null);
 });
 await check('block removes remarks, suppresses people and preserves strict block redaction',async()=>{
  await mutual();await remark(a,sa,b,'A secret');await action(b,sb,'block',{author_id:a,value:true});
  assert.deepEqual((await action(a,sa,'friends')).items,[]);await assert.rejects(remark(a,sa,b,'No'),/unavailable/);
  assert.equal((await action(b,sb,'blocked')).items[0].remark,null);
  assert.equal((await db.query('select count(*)::int n from private.friend_remarks')).rows[0].n,0);
 });
 await check('new APIs reject removed and expired sessions and banned peers',async()=>{
  await mutual();await db.query('update auth.sessions set not_after=now()-interval \'1 second\' where id=$1::uuid',[sa]);
  for(const name of ['friends','friend_remark_update','notifications_read'])await assert.rejects(action(a,sa,name,{author_id:b,remark:'X'}),/invalid_session/);
  await db.query('update auth.sessions set not_after=null where id=$1::uuid',[sa]);
  await db.query('delete from auth.sessions where id=$1::uuid',[sa]);await assert.rejects(remark(a,sa,b,'No'),/invalid_session/);
  await db.query('update auth.users set banned_until=now()+interval \'1 day\' where id=$1::uuid',[b]);
  assert.deepEqual((await action(c,sc,'friends')).items,[]);await assert.rejects(remark(c,sc,b,'No'),/unavailable/);
 });
 await check('account deletion cascades owner and target remarks and keeps own-only history',async()=>{
  await mutual();await remark(a,sa,b,'Private');await remark(b,sb,a,'Private back');
  const convo=(await action(a,sa,'conversation_open',{author_id:b})).conversation;
  await action(a,sa,'send_message',{conversation_id:convo.id,id:'30000000-0000-4000-8000-000000000001',body:'Mine'});
  await action(b,sb,'send_message',{conversation_id:convo.id,id:'30000000-0000-4000-8000-000000000002',body:'Peer'});
  await db.query('delete from auth.users where id=$1::uuid',[b]);
  assert.equal((await db.query('select count(*)::int n from private.friend_remarks')).rows[0].n,0);
  const history=await action(a,sa,'messages',{conversation_id:convo.id});assert.equal(history.conversation.read_only,true);assert.equal(history.conversation.peer,null);assert.deepEqual(history.items.map(x=>x.body),['Mine']);
 });
 await check('activity read is one owner batch, preserves private chat unread and emits one hint',async()=>{
  await follow(b,sb,a);await follow(c,sc,a);await follow(d,sd,a);await follow(a,sa,b);
  const convo=(await action(a,sa,'conversation_open',{author_id:b})).conversation;
  await action(b,sb,'send_message',{conversation_id:convo.id,id:'30000000-0000-4000-8000-000000000003',body:'Private remains unread'});
  const before=await action(a,sa,'unread');assert.equal(before.messages,1);assert.equal(before.notifications,3);
  await db.exec('delete from public.social_events');const read=await action(a,sa,'notifications_read');assert.equal(read.updated_count,3);
  assert.deepEqual(await action(a,sa,'unread'),{messages:1,notifications:0});
  assert.deepEqual((await db.query('select user_id,kind from public.social_events')).rows,[{user_id:a,kind:'notifications'}]);
  assert.equal((await action(b,sb,'unread')).notifications,1);
  await action(a,sa,'notifications_read');assert.equal((await db.query('select count(*)::int n from public.social_events')).rows[0].n,1);
 });
 await check('new tables and helpers have no direct client grants and public RPC stays service only',async()=>{
  const acl=(await db.query("select has_table_privilege('authenticated','private.friend_remarks','SELECT') client_read,has_table_privilege('anon','private.friend_remarks','INSERT') anon_write,has_function_privilege('anon','public.social_action(uuid,uuid,text,jsonb)','EXECUTE') anon,has_function_privilege('authenticated','public.social_action(uuid,uuid,text,jsonb)','EXECUTE') authenticated,has_function_privilege('service_role','public.social_action(uuid,uuid,text,jsonb)','EXECUTE') service,has_function_privilege('service_role','private.social_action_before_friend_remarks(uuid,uuid,text,jsonb)','EXECUTE') helper")).rows[0];
  assert.deepEqual(acl,{client_read:false,anon_write:false,anon:false,authenticated:false,service:true,helper:false});
  assert.equal((await db.query("select relrowsecurity from pg_class where oid='private.friend_remarks'::regclass")).rows[0].relrowsecurity,true);
 });
 console.log(JSON.stringify({passed,failed,cloudCalls:0,scope:'Real social SQL with isolated minimal Auth/session/community fixtures; no hosted Auth, realtime delivery or concurrency proof.'}));
 if(failed)process.exitCode=1;
}finally{await db.close();}
