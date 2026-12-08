// Real SQL/PLpgSQL in an isolated in-memory Postgres; no credentials/network.
// node supabase/tests/comment_safety_test.mjs /tmp/hihey-pglite/package/dist/index.js
// KIKO_COMMENT_SAFETY_BASELINE=1 skips the new migration to prove RED.
import {readFile,readdir} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
const {PGlite}=await import(process.argv[2]?pathToFileURL(process.argv[2]).href:'@electric-sql/pglite');
const db=new PGlite();let passed=0,failed=0;
const read=n=>readFile(new URL(`../migrations/${n}`,import.meta.url),'utf8');
try{
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema auth;create schema private;create schema storage;
 create table auth.users(id uuid primary key,deleted_at timestamptz,banned_until timestamptz,is_anonymous boolean default false);
 create table auth.sessions(id uuid primary key,user_id uuid references auth.users on delete cascade,not_after timestamptz);
 create function auth.uid() returns uuid language sql as $$select null::uuid$$;
 create function auth.jwt() returns jsonb language sql as $$select '{}'::jsonb$$;
 create table public.profiles(id uuid primary key references auth.users on delete cascade,display_name text,avatar_url text);
 grant update(avatar_url) on public.profiles to authenticated;
 create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
 create table private.account_erased_media_keys(owner_hash bytea primary key);
 create function private.account_deletion_hash(v text) returns bytea language sql immutable as $$select decode(md5(v),'hex')$$;
 create table private.support_erased_operations(operation_hash bytea primary key);
 `);
 await db.exec(await read('20261202101335_community_media.sql'));
 await db.exec((await read('20261203030026_social_messages.sql')).replace('alter publication supabase_realtime add table public.social_events;',''));
 await db.exec(await read('20261203063655_support_reports.sql'));
 // Keep the existing deletion operation wrapper and its expired-operation guard.
 const deletion=await read('20261203082036_account_deletion.sql');
 await db.exec(deletion.slice(deletion.indexOf('-- Legacy bodies are retained'),deletion.indexOf('create or replace function private.support_audit_immutable')));
 await db.exec('revoke all on function public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) from public,anon,authenticated;grant execute on function public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) to service_role;');
 // Existing photo migration checks deletion discovery signatures; these functions
 // run the actual production bodies against the fixture storage metadata.
 await db.exec(`create table storage.objects(id uuid primary key,bucket_id text,name text,owner uuid,owner_id text);`);
 const getFunction=name=>{const start=deletion.indexOf(`create function ${name}(`);if(start<0)throw Error(`Missing ${name}`);return deletion.slice(start,deletion.indexOf('$$;',start)+3);};
 await db.exec(getFunction('private.account_deletion_objects'));
 await db.exec(getFunction('private.account_deletion_retired'));
 // Load the actual native-account deletion purge and immutable-audit guard.
 // Storage safety is an environment boundary fixture (empty local metadata).
 await db.exec(deletion.slice(deletion.indexOf('create table private.account_deletion_jobs('),deletion.indexOf('create unique index account_deletion_active_user')));
 await db.exec(`create table private.commerce_orders(id uuid primary key,user_id uuid,product_id text);
 create table private.commerce_erased_orders(order_hash bytea primary key,product_id text);
 create function private.account_deletion_storage_safe() returns boolean language sql as $$select true$$;`);
 await db.exec(getFunction('public.account_deletion_pending'));
 await db.exec(deletion.slice(deletion.indexOf('alter function private.social_available(uuid)'),deletion.indexOf('alter policy profiles_select_own')));
 await db.exec(getFunction('public.account_deletion_step'));
 const auditStart=deletion.indexOf('create or replace function private.support_audit_immutable');
 await db.exec(deletion.slice(auditStart,deletion.indexOf('end $$;',auditStart)+7));
 await db.exec(await read('20261204061821_community_photo_posts.sql'));
 if(process.env.KIKO_COMMENT_SAFETY_BASELINE!=='1'){
  const migration=(await readdir(new URL('../migrations/',import.meta.url))).find(n=>n.endsWith('_comment_safety.sql'));
  if(!migration)throw Error('Generate comment_safety migration before GREEN');
  await db.exec(await read(migration));
 }
 const fixture=await readFile(new URL('./comment_safety_regression.sql',import.meta.url),'utf8');
 const pieces=fixture.split(/^-- CASE /m);await db.exec(pieces.shift());
 for(const piece of pieces){const newline=piece.indexOf('\n'),label=piece.slice(0,newline).trim();
  try{await db.exec(piece.slice(newline));passed++;console.log(`PASS ${label}`);}
  catch(error){failed++;console.error(`FAIL ${label}: ${error.message}`);await db.exec('rollback');}
 }
 console.log(JSON.stringify({passed,failed,cloudCalls:0,scope:'Actual community/social/support SQL plus account purge; fixture Auth/Storage and storage-safety boundary. No native, hosted Auth or concurrent-session claim.'}));if(failed)process.exitCode=1;
}finally{await db.close();}
