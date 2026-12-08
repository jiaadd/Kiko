// Isolated in-memory PostgreSQL via existing PGlite. Never opens a network connection.
// Loads real community baseline SQL, its current social authority wrapper, account
// deletion discovery helpers and this migration. Auth/storage tables are test stubs.
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
import {PGlite} from '/tmp/hihey-pglite/package/dist/index.js';
const root='/Users/shangbao666/Desktop/Project/Kiko';
const read=p=>readFile(`${root}/${p}`,'utf8');
const db=new PGlite();let checks=0;
const ok=(value,message)=>{assert(value,message);checks++;console.log(`PASS ${message}`);};
const a='11111111-1111-4111-8111-111111111111',b='22222222-2222-4222-8222-222222222222',sa='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',sb='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const sqlFunction=(source,name)=>{const escaped=name.replaceAll('.','\\.');const found=source.match(new RegExp(`create(?: or replace)? function ${escaped}\\([^]*?\\$\\$;`,'i'));assert(found,`Missing existing SQL function ${name}`);return found[0];};
const call=async(action,payload={},who=a)=>{
 const r=await db.query('select public.community_action($1::uuid,$2::uuid,$3,$4::jsonb) result',[who,who===a?sa:sb,action,JSON.stringify(payload)]);return r.rows[0].result;
};
const reject=async(fn,want,message)=>{let caught;try{await fn();}catch(error){caught=error;}assert(caught,message);if(want)assert.equal(caught.message,want);checks++;console.log(`PASS ${message}`);};
const photo=id=>({id,caption:'Photo caption',destination_id:'JP-TYO',media_type:'image',images:[{bytes:3,width:1200,height:800},{bytes:4,width:800,height:1200}]});
try{
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema auth;create schema storage;
 create table auth.users(id uuid primary key,banned_until timestamptz);
 create table auth.sessions(id uuid primary key,user_id uuid,not_after timestamptz);
 create table public.profiles(id uuid primary key,display_name text,avatar_url text);
 create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[],type text default 'STANDARD',versioning_status text default 'DISABLED');
 create table storage.objects(id uuid primary key,bucket_id text,name text,owner uuid,owner_id text);
 insert into auth.users(id) values('${a}'),('${b}');insert into auth.sessions(id,user_id) values('${sa}','${a}'),('${sb}','${b}');
 insert into public.profiles values('${a}','Owner',null),('${b}','Viewer',null);`);
 await db.exec(await read('supabase/migrations/20261202101335_community_media.sql'));
 const social=await read('supabase/migrations/20261203030026_social_messages.sql');
 await db.exec(`create function private.social_available(u uuid) returns boolean language sql stable set search_path='' as $$select exists(select 1 from auth.users where id=u and (banned_until is null or banned_until<=now()));$$;
 create function private.social_live(u uuid,s uuid) returns boolean language sql stable set search_path='' as $$select private.social_available(u) and exists(select 1 from auth.sessions where id=s and user_id=u);$$;
 create function private.social_pair(a uuid,b uuid) returns void language sql set search_path='' as $$select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(a,b)::text||greatest(a,b)::text,1));$$;
 alter function public.community_action(uuid,uuid,text,jsonb) rename to community_action_legacy;
 alter function public.community_action_legacy(uuid,uuid,text,jsonb) set schema private;
 revoke all on function private.community_action_legacy(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;`);
 await db.exec(sqlFunction(social,'private.community_visible'));
 await db.exec(sqlFunction(social,'public.community_action'));
 await db.exec(await read('supabase/migrations/20261203042413_commerce_wallet.sql'));
 const deletion=await read('supabase/migrations/20261203082036_account_deletion.sql');
 await db.exec(`create table private.account_erased_media_keys(owner_hash bytea primary key);
 create function private.account_deletion_hash(v text) returns bytea language sql immutable set search_path='' as $$select decode(md5(v),'hex');$$;`);
 await db.exec(sqlFunction(deletion,'private.account_deletion_objects'));
 await db.exec(sqlFunction(deletion,'private.account_deletion_retired'));
 await db.exec(`revoke all on all functions in schema private from public,anon,authenticated,service_role;
 revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
 grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;`);
 await db.exec(await read('supabase/migrations/20261204061821_community_photo_posts.sql'));
 const id='33333333-3333-4333-8333-333333333333',manifest=photo(id);
 const prepared=await call('prepare_upload',manifest);
 ok(prepared.media_type==='image'&&prepared._upload.images.length===2,'photo prepare creates real two-image manifest');
 assert.deepEqual(await call('prepare_upload',manifest),prepared);ok(true,'same photo UUID and manifest retries idempotently');
 const row=(await db.query('select video_path,video_bytes,duration_seconds,cover_path from public.short_videos where id=$1',[id])).rows[0];
 ok(row.video_path===null&&row.video_bytes===null&&row.duration_seconds===null&&row.cover_path===`${a}/${id}/image-1.jpg`,'photo row has no fake MP4 or duration');
 for(const [label,change] of [['reorder',{images:[...manifest.images].reverse()}],['size',{images:[{...manifest.images[0],bytes:4},manifest.images[1]]}],['caption',{caption:'changed'}],['destination',{destination_id:'US'}]])await reject(()=>call('prepare_upload',{...manifest,...change}),'upload_conflict',`photo ${label} is immutable for upload UUID`);
 await reject(()=>call('prepare_upload',{...manifest,media_type:'video',images:undefined,duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3}),'upload_conflict','video cannot reuse photo UUID');
 await reject(()=>call('prepare_upload',manifest,b),'forbidden','foreign owner cannot claim photo UUID');
 for(const [label,change] of [['empty images',{images:[]}],['ten images',{images:Array(10).fill(manifest.images[0])}],['nested unknown field',{images:[{...manifest.images[0],path:'foreign'}]}],['oversize',{images:[{bytes:8388609,width:1,height:1}]}],['fractional size',{images:[{bytes:3.5,width:1,height:1}]}],['mixed video fields',{video_bytes:12}],['top-level server fields',{_media_validated:true}],['missing byte size',{images:[{width:1,height:1}]}]])await reject(()=>call('prepare_upload',{...manifest,id:crypto.randomUUID(),...change}),'invalid_input',`SQL rejects ${label} photo input`);
 await reject(()=>call('submit',{id}),'upload_incomplete','unattested submit cannot reserve diamonds');
 await reject(()=>call('submit',{id,_media_validated:true}),'insufficient_balance','photo submit refuses insufficient balance');
 const claim=await call('checkin');ok(claim.available===10&&claim.reserved===0,'existing checkin funds exactly one post');
 const first=await call('submit',{id,_media_validated:true}),second=await call('submit',{id,_media_validated:true});
 ok(first.wallet.available===0&&second.wallet.available===0&&second.wallet.reserved===10,'repeated photo submit reserves exactly 10 once');
 ok(second.video.media_type==='image'&&second.video.duration_seconds===0&&second.video._video_path===null&&second.video._image_paths.length===2,'pending photo projection exposes only image internals');
 let ledger=(await db.query('select kind,amount from private.diamond_ledger where event_key=$1',[`${id}:reserve`])).rows;
 ok(ledger.length===1&&ledger[0].amount===10,'photo reservation records one existing ledger event');
 await db.query('select public.community_moderate($1,$2,$3)',[id,'reject','Review rejected']);
 await db.query('select public.community_moderate($1,$2,$3)',[id,'reject','Review rejected']);
 ok((await call('wallet')).available===10&&(await call('wallet')).reserved===0,'repeated rejected photo review releases reservation once');
 const publicId='44444444-4444-4444-8444-444444444444';await call('prepare_upload',photo(publicId));await call('submit',{id:publicId,_media_validated:true});
 await db.query('select public.community_moderate($1,$2,$3)',[publicId,'approve',null]);await db.query('select public.community_moderate($1,$2,$3)',[publicId,'approve',null]);
 ok((await call('wallet')).available===0&&(await call('wallet')).reserved===0,'photo approval commits exactly once without refund');
 ok((await call('feed',{},b)).items.some(x=>x.id===publicId&&x.media_type==='image'&&x._image_paths.length===2),'published photo enters normal feed');
 ok((await call('detail',{id:publicId},b)).video._video_path===null,'photo detail never requests MP4 playback');
 await call('like',{id:publicId,value:true},b);await call('save',{id:publicId,value:true},b);
 const comment=await call('create_comment',{id:publicId,comment_id:crypto.randomUUID(),body:'Beautiful views'},b);ok(comment.comment.body==='Beautiful views','normal photo comment persists');
 await call('report',{id:publicId,report_id:crypto.randomUUID(),reason:'other'},b);
 ok((await call('saved',{},b)).items[0].is_liked,'photo like/save/report use existing relations');
 await call('block',{author_id:a,value:true},b);
 assert.deepEqual((await call('saved',{},b)).items,[{id:publicId,available:false}]);ok(true,'blocked photo Saved projection is exact tombstone');
 await reject(()=>call('detail',{id:publicId},b),'video_unavailable','blocked photo detail is unavailable');
 await call('block',{author_id:a,value:false},b);
 const removed=await call('delete_video',{id:publicId});assert.deepEqual(removed._cleanup,[`${a}/${publicId}/image-1.jpg`,`${a}/${publicId}/image-2.jpg`]);ok(true,'photo deletion cleans every image exactly once');
 ok((await call('wallet')).available===0,'published photo deletion has no refund');
 const videoId='55555555-5555-4555-8555-555555555555',video={id:videoId,caption:'Video',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3};
 ok(Boolean((await call('prepare_upload',video))._upload.video_path),'legacy video prepare without media_type is preserved');
 await reject(()=>call('prepare_upload',{...photo(videoId)}),'upload_conflict','photo cannot reuse existing video UUID');
 await reject(()=>db.query('update public.short_videos set image_manifest=$2::jsonb where id=$1',[id,JSON.stringify([{path:`${a}/${id}/image-1.jpg`,bytes:4,width:1200,height:800}])]),'upload_conflict','database rejects photo manifest mutation after creation');
 const discoveredName=`${a}/orphan/image-9.jpg`;await db.query('insert into storage.objects values($1,$2,$3,null,null)',[crypto.randomUUID(),'kiko-videos',discoveredName]);
 ok((await db.query('select * from private.account_deletion_objects($1)',[a])).rows.some(x=>x.name===discoveredName),'account deletion discovers owner-prefix photo even without Storage owner metadata');
 await db.query('insert into private.account_erased_media_keys values(private.account_deletion_hash($1))',[a]);
 ok((await db.query("select private.account_deletion_retired('kiko-videos',$1,null,null) retired",[discoveredName])).rows[0].retired,'late JPEG upload after account removal is eligible for existing retirement sweeper');
 const acl=(await db.query("select has_function_privilege('anon','public.community_action(uuid,uuid,text,jsonb)','EXECUTE') anon,has_function_privilege('authenticated','public.community_action(uuid,uuid,text,jsonb)','EXECUTE') authenticated,has_function_privilege('service_role','public.community_action(uuid,uuid,text,jsonb)','EXECUTE') service,has_function_privilege('service_role','private.community_action_before_photos(uuid,uuid,text,jsonb)','EXECUTE') helper")).rows[0];
 ok(!acl.anon&&!acl.authenticated&&acl.service&&!acl.helper,'photo wrapper keeps clients and service callers out of internal helpers');
 // Deterministically model a competing photo row becoming visible when video
 // prepare acquires the existing wallet path. All production SQL still executes;
 // this fixture supplies only that intervening commit, not a replacement result.
 // Actual separate-session lock waiting is covered by photo_locking_test.js.
 const raceId='66666666-6666-4666-8666-666666666666';
 await db.exec(`alter function private.community_action_before_photos(uuid,uuid,text,jsonb) rename to community_action_before_photo_race_fixture;
 create table private.photo_race_fixture(done boolean not null);insert into private.photo_race_fixture values(false);
 create function private.community_action_before_photos(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$begin
 if p_user_id='${a}' and not (select done from private.photo_race_fixture) and p_action in ('wallet','prepare_upload') then
 update private.photo_race_fixture set done=true;
 insert into public.short_videos(id,user_id,caption,media_type,image_manifest,cover_path,width,height,cover_bytes)
 values('${raceId}','${a}','Racy','image',jsonb_build_array(jsonb_build_object('path','${a}/${raceId}/image-1.jpg','bytes',3,'width',1,'height',1)),'${a}/${raceId}/image-1.jpg',1,1,3);
 end if;
 return private.community_action_before_photo_race_fixture(p_user_id,p_session_id,p_action,p_payload);
 end $$;`);
 await reject(()=>call('prepare_upload',{id:raceId,caption:'Racy',duration_seconds:1,width:1,height:1,video_bytes:12,cover_bytes:3}),'upload_conflict','video rechecks media kind after wallet acquisition exposes a competing photo');
 console.log(`SQL_RESULT ${checks} checks passed`);
}finally{await db.close();}
