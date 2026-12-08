-- Module7. Service-only orchestration; no Storage metadata writes.
create table private.account_deletion_jobs(
 request_id uuid primary key,user_id uuid,requested_at timestamptz not null default clock_timestamp(),
 safety_until timestamptz not null default clock_timestamp()+interval '3 hours',phase text not null default 'requested' check(phase in ('requested','purged','finished')),
 lease_token uuid,lease_until timestamptz,next_attempt timestamptz not null default clock_timestamp(),attempts int not null default 0,last_error text check(last_error in ('retry','storage_configuration','busy')),finished_at timestamptz,
 check((phase='finished' and user_id is null and lease_token is null and lease_until is null and last_error is null) or (phase<>'finished' and user_id is not null)));
create unique index account_deletion_active_user on private.account_deletion_jobs(user_id) where user_id is not null;
create table private.account_deletion_wakes(token_hash bytea primary key,expires_at timestamptz not null);
create table private.support_erased_operations(operation_hash bytea primary key);
create table private.commerce_erased_orders(order_hash bytea primary key,product_id text not null);
create table private.account_erased_media_keys(owner_hash bytea primary key);
create table private.account_deletion_media(object_id uuid primary key,bucket_id text not null,name text not null,detected_at timestamptz not null default clock_timestamp(),next_attempt timestamptz not null default clock_timestamp(),batch_id uuid,lease_token uuid,lease_until timestamptz);
create table private.account_deletion_config(singleton boolean primary key default true check(singleton),hmac_key bytea not null check(octet_length(hmac_key)=32),scan_cursor uuid);
-- This key is never returned by any API or readback.
insert into private.account_deletion_config(hmac_key) values(extensions.gen_random_bytes(32));
do $$ declare t text;begin
 foreach t in array array['account_deletion_jobs','account_deletion_wakes','support_erased_operations','commerce_erased_orders','account_erased_media_keys','account_deletion_media','account_deletion_config'] loop
 execute format('alter table private.%I enable row level security',t);execute format('revoke all on private.%I from public,anon,authenticated,service_role',t);
 end loop;
end $$;
create function private.account_deletion_hash(v text) returns bytea language sql stable set search_path='' as $$
 select extensions.hmac(convert_to(v,'UTF8'),hmac_key,'sha256') from private.account_deletion_config where singleton;
$$;
create function public.account_deletion_pending(p_user_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.account_deletion_jobs where user_id=p_user_id and phase<>'finished');
$$;
alter function private.social_available(uuid) rename to social_available_before_deletion;
create function private.social_available(u uuid) returns boolean language sql stable set search_path='' as $$
 select private.social_available_before_deletion(u) and not public.account_deletion_pending(u);
$$;
alter policy profiles_select_own on public.profiles using ((select auth.uid())=id and (select public.social_event_session()));
alter policy profiles_update_own on public.profiles using ((select auth.uid())=id and (select public.social_event_session())) with check ((select auth.uid())=id and (select public.social_event_session()));
create function private.account_deletion_identity(u uuid,s uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from auth.users a join auth.sessions b on b.user_id=a.id where a.id=u and a.deleted_at is null and not coalesce(a.is_anonymous,false) and b.id=s and (b.not_after is null or b.not_after>clock_timestamp()) and (a.banned_until is null or a.banned_until<=clock_timestamp()));
$$;
create function public.account_deletion_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare j private.account_deletion_jobs;r uuid;begin
 if not private.account_deletion_identity(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'invalid_request';end if;
 if p_action='status' then if p_payload<>'{}'::jsonb then raise exception 'invalid_request';end if;
 elsif p_action='request' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('request_id','confirmation')) or coalesce(p_payload->>'confirmation','')<>'DELETE' or p_payload->>'request_id' is null then raise exception 'invalid_request';end if;r:=(p_payload->>'request_id')::uuid;
 else raise exception 'invalid_request';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('deletion:'||p_user_id::text,8712));
 -- Blocks Auth removal while the acceptance transaction binds its session.
 perform 1 from auth.users where id=p_user_id for key share;
 if not private.account_deletion_identity(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 select * into j from private.account_deletion_jobs where user_id=p_user_id;
 if j.request_id is null and p_action='request' then
 if exists(select 1 from private.account_deletion_jobs where request_id=r) then raise exception 'operation_conflict';end if;
 insert into private.account_deletion_jobs(request_id,user_id) values(r,p_user_id) returning * into j;
 insert into private.account_erased_media_keys values(private.account_deletion_hash(p_user_id::text)) on conflict do nothing;
 perform private.social_hint(p_user_id,'profile');
 end if;
 if j.request_id is null then return jsonb_build_object('status','none');end if;
 return jsonb_build_object('status',case when j.phase='requested' then 'accepted' else 'processing' end,'request_id',j.request_id,'requested_at',j.requested_at);
exception when unique_violation then raise exception 'operation_conflict';when invalid_text_representation then raise exception 'invalid_request';
end $$;

-- Keep the peer's own history when the departing sender cascades.
alter table public.social_conversations drop constraint social_conversations_low_id_fkey,drop constraint social_conversations_high_id_fkey,alter column low_id drop not null,alter column high_id drop not null;
alter table public.social_conversations add foreign key(low_id) references public.profiles(id) on delete set null,add foreign key(high_id) references public.profiles(id) on delete set null;
-- Existing low<high CHECK/unique continue to constrain pairs; NULL is allowed on DELETE only.
create function private.account_deletion_conversation_insert() returns trigger language plpgsql set search_path='' as $$ begin
 if new.low_id is null or new.high_id is null then raise exception 'unavailable';end if;return new;
end $$;
create trigger account_deletion_conversation_insert before insert on public.social_conversations for each row execute function private.account_deletion_conversation_insert();
create function private.account_deletion_readonly(u uuid,c public.social_conversations) returns boolean language sql stable set search_path='' as $$
 select private.social_available(u) and ((c.low_id=u and c.high_id is null) or (c.high_id=u and c.low_id is null));
$$;
alter function private.social_message(uuid,public.social_messages) rename to social_message_before_deletion;
create function private.social_message(u uuid,m public.social_messages) returns jsonb language sql stable set search_path='' as $$
 select case when m.sender_id=u and exists(select 1 from public.social_conversations c where c.id=m.conversation_id and private.account_deletion_readonly(u,c)) then
 jsonb_build_object('id',m.id,'conversation_id',m.conversation_id,'sender_id',m.sender_id,'body',m.body,'image_url',null,'_image_path',m.image_path,'created_at',m.created_at,'is_owner',true,'read_by_peer',false)
 else private.social_message_before_deletion(u,m) end;
$$;
alter function private.social_conversation(uuid,public.social_conversations) rename to social_conversation_before_deletion;
create function private.social_conversation(u uuid,c public.social_conversations) returns jsonb language sql stable set search_path='' as $$
 select case when private.account_deletion_readonly(u,c) then jsonb_build_object('id',c.id,'peer',null,'available',false,'read_only',true,'last_message',(select private.social_message(u,m) from public.social_messages m where m.conversation_id=c.id and m.sender_id=u order by created_at desc,id desc limit 1),'unread_count',0,'updated_at',c.updated_at)
 else private.social_conversation_before_deletion(u,c)||jsonb_build_object('read_only',false) end;
$$;
alter function public.social_action(uuid,uuid,text,jsonb) set schema private;
alter function private.social_action(uuid,uuid,text,jsonb) rename to social_action_before_deletion;
revoke all on function private.social_action_before_deletion(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.social_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.social_conversations;rowdata record;items jsonb:='[]';lim int:=coalesce((p_payload->>'limit')::int,20);ct timestamptz;ci uuid;tail jsonb;n int:=0;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload->>'conversation_id' is not null then select * into c from public.social_conversations where id=(p_payload->>'conversation_id')::uuid and p_user_id in (low_id,high_id);end if;
 if c.id is not null and private.account_deletion_readonly(p_user_id,c) and p_action<>'messages' then raise exception 'unavailable';end if;
 if p_action='conversations' or (p_action='messages' and c.id is not null and private.account_deletion_readonly(p_user_id,c)) then
 if lim not between 1 and 20 then raise exception 'invalid_input';end if;
 if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;if ct is null or ci is null then raise exception 'invalid_input';end if;end if;
 if p_action='conversations' then
 for rowdata in select x.* from public.social_conversations x where p_user_id in (x.low_id,x.high_id) and (private.account_deletion_readonly(p_user_id,x) or (private.social_available(x.low_id) and private.social_available(x.high_id) and not private.community_blocked(x.low_id,x.high_id))) and (ct is null or (x.updated_at,x.id)<(ct,ci)) order by x.updated_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_conversation(p_user_id,rowdata::public.social_conversations));tail:=jsonb_build_object('timestamp',rowdata.updated_at,'id',rowdata.id);end loop;
 else
 for rowdata in select x.* from public.social_messages x where conversation_id=c.id and sender_id=p_user_id and (ct is null or (created_at,id)<(ct,ci)) order by created_at desc,id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_message(p_user_id,rowdata::public.social_messages));tail:=jsonb_build_object('timestamp',rowdata.created_at,'id',rowdata.id);end loop;
 end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 return jsonb_build_object('items',items,'next_cursor',case when n>lim then tail else null end)||case when p_action='messages' then jsonb_build_object('conversation',private.social_conversation(p_user_id,c)) else '{}'::jsonb end;
 end if;
 return private.social_action_before_deletion(p_user_id,p_session_id,p_action,p_payload);
end $$;

-- Legacy bodies are retained verbatim under private names, with no direct grants.
alter function public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) set schema private;
alter function private.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) rename to support_review_report_before_deletion;
revoke all on function private.support_review_report_before_deletion(uuid,text,uuid,text,text,text,text,text,timestamptz) from public,anon,authenticated,service_role;
create function public.support_review_report(p_operation_id uuid,p_source text,p_report_id uuid,p_expected_status text,p_new_status text,p_action text,p_operator_id text,p_private_note text,p_restriction_until timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$ begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text,6096));
 if exists(select 1 from private.support_erased_operations where operation_hash=private.account_deletion_hash(p_operation_id::text)) then raise exception 'operation_expired';end if;
 return private.support_review_report_before_deletion(p_operation_id,p_source,p_report_id,p_expected_status,p_new_status,p_action,p_operator_id,p_private_note,p_restriction_until);
end $$;
create or replace function private.support_audit_immutable() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='DELETE' and current_user='postgres' and exists(select 1 from private.account_deletion_jobs j where j.request_id=nullif(current_setting('kiko.erasure_request',true),'')::uuid and j.lease_token=nullif(current_setting('kiko.erasure_lease',true),'')::uuid and j.lease_until>clock_timestamp() and j.phase='requested') and exists(select 1 from private.support_erased_operations where operation_hash=private.account_deletion_hash(old.operation_id::text)) then return old;end if;
 raise exception 'audit_immutable';
end $$;
alter function public.commerce_settle(uuid,uuid,jsonb,jsonb) set schema private;
alter function private.commerce_settle(uuid,uuid,jsonb,jsonb) rename to commerce_settle_before_deletion;
revoke all on function private.commerce_settle_before_deletion(uuid,uuid,jsonb,jsonb) from public,anon,authenticated,service_role;
create function public.commerce_settle(p_user_id uuid,p_session_id uuid,p_tx jsonb,p_notification jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$ declare product text;begin
 if p_notification is null and not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 -- Only the unchanged server Apple verifier supplies p_tx; no client RPC grants.
 select product_id into product from private.commerce_erased_orders where order_hash=private.account_deletion_hash(((p_tx->>'order_id')::uuid)::text);
 if found then
 if jsonb_typeof(p_tx) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_tx) k where k not in ('transaction_id','order_id','product_id','environment','state_time','revoked')) or p_tx->>'state_time' is null or product is distinct from p_tx->>'product_id' or coalesce(p_tx->>'transaction_id','') !~ '^[0-9]{1,40}$' or coalesce(p_tx->>'environment','') not in ('Production','Sandbox') or jsonb_typeof(p_tx->'revoked') is distinct from 'boolean' or (p_tx->>'state_time')::bigint<=0 then raise exception 'transaction_mismatch';end if;
 return jsonb_build_object('transaction_id',p_tx->>'transaction_id','finish_transaction',true,'outcome','account_deleted');end if;
 return private.commerce_settle_before_deletion(p_user_id,p_session_id,p_tx,p_notification);
end $$;

create function private.account_deletion_retired(bucket text,path text,owner uuid,owner_id text) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.account_erased_media_keys k where
 (owner is not null and k.owner_hash=private.account_deletion_hash(owner::text)) or
 (owner_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(owner_id))) or
 (bucket in ('kiko-social','kiko-videos') and split_part(path,'/',1) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(split_part(path,'/',1)))));
$$;
create function private.account_deletion_sweep() returns void language plpgsql set search_path='' as $$
declare cursor_id uuid;last_id uuid;obj record;begin
 if not exists(select 1 from private.account_erased_media_keys) then return;end if;
 select scan_cursor into cursor_id from private.account_deletion_config where singleton for update;
 for obj in select id,bucket_id,name,owner,owner_id from storage.objects where cursor_id is null or id>cursor_id order by id limit 1000 loop
 last_id:=obj.id;
 if private.account_deletion_retired(obj.bucket_id,obj.name,obj.owner,obj.owner_id) then insert into private.account_deletion_media(object_id,bucket_id,name) values(obj.id,obj.bucket_id,obj.name) on conflict do nothing;end if;
 end loop;
 update private.account_deletion_config set scan_cursor=last_id where singleton;
end $$;
create function private.account_deletion_storage_safe() returns boolean language sql stable set search_path='' as $$
 select (select count(*)=2 from storage.buckets where id in ('kiko-social','kiko-videos') and type::text='STANDARD' and versioning_status='DISABLED' and not public)
 and not exists(select 1 from storage.buckets where type::text<>'STANDARD' or versioning_status is distinct from 'DISABLED')
 and not exists(select 1 from storage.objects where is_versioned or is_delete_marker or archived_at is not null)
 -- Multipart uploads cannot be retired through the supported non-resumable API.
 -- Conservatively fence all work while any multipart upload exists.
 and not exists(select 1 from storage.s3_multipart_uploads);
$$;
create function private.account_deletion_objects(u uuid) returns table(bucket_id text,name text) language sql stable set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o where o.owner=u or lower(o.owner_id)=u::text or (o.bucket_id in ('kiko-social','kiko-videos') and lower(split_part(o.name,'/',1))=u::text);
$$;
create function public.account_deletion_claim(p_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare j private.account_deletion_jobs;batch uuid;lease uuid;job_due timestamptz;media_due timestamptz;begin
 if p_token is null or p_token !~ '^[0-9a-f]{64}$' then raise exception 'invalid_wake';end if;
 delete from private.account_deletion_wakes where token_hash=extensions.digest(p_token,'sha256') and expires_at>clock_timestamp();if not found then raise exception 'invalid_wake';end if;
 select min(next_attempt) into job_due from private.account_deletion_jobs where phase<>'finished' and next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp());
 select min(next_attempt) into media_due from private.account_deletion_media where next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp());
 if media_due is not null and (job_due is null or media_due<job_due) then
 batch:=gen_random_uuid();lease:=gen_random_uuid();
 update private.account_deletion_media set batch_id=batch,lease_token=lease,lease_until=clock_timestamp()+interval '120 seconds' where object_id in(select object_id from private.account_deletion_media where next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp()) order by next_attempt,detected_at,object_id for update skip locked limit 100);
 if found then return jsonb_build_object('kind','media','request_id',batch,'lease_token',lease);end if;
 end if;
 select * into j from private.account_deletion_jobs where phase<>'finished' and next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp()) order by next_attempt,requested_at,request_id for update skip locked limit 1;
 if not found then return jsonb_build_object('kind','empty');end if;
 lease:=gen_random_uuid();update private.account_deletion_jobs set lease_token=lease,lease_until=clock_timestamp()+interval '120 seconds',attempts=attempts+1 where request_id=j.request_id;
 return jsonb_build_object('kind','account','request_id',j.request_id,'lease_token',lease);
end $$;

create function public.account_deletion_step(p_request_id uuid,p_lease_token uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$
declare j private.account_deletion_jobs;objects jsonb;op uuid;affected uuid[];saved_timeout text:=current_setting('lock_timeout');begin
 if p_payload is distinct from '{}'::jsonb then raise exception 'invalid_request';end if;
 if p_action in ('media_manifest','media_finish','media_retry') then
 perform 1 from private.account_deletion_media where batch_id=p_request_id and lease_token=p_lease_token and lease_until>clock_timestamp() for update;
 if not found then raise exception 'invalid_lease';end if;
 if p_action='media_retry' then update private.account_deletion_media set batch_id=null,lease_token=null,lease_until=null,next_attempt=clock_timestamp()+interval '1 minute' where batch_id=p_request_id and lease_token=p_lease_token;return jsonb_build_object('retry',true);end if;
 if not private.account_deletion_storage_safe() then raise exception 'storage_configuration';end if;
 if p_action='media_manifest' then
 select coalesce(jsonb_agg(jsonb_build_object('bucket_id',o.bucket_id,'name',o.name)),'[]') into objects from storage.objects o join private.account_deletion_media m on m.object_id=o.id and m.bucket_id=o.bucket_id and m.name=o.name where m.batch_id=p_request_id and m.lease_token=p_lease_token and private.account_deletion_retired(o.bucket_id,o.name,o.owner,o.owner_id);
 return jsonb_build_object('objects',objects);
 end if;
 delete from private.account_deletion_media m where m.batch_id=p_request_id and m.lease_token=p_lease_token and not exists(select 1 from storage.objects o where o.id=m.object_id and o.bucket_id=m.bucket_id and o.name=m.name and private.account_deletion_retired(o.bucket_id,o.name,o.owner,o.owner_id));
 update private.account_deletion_media set batch_id=null,lease_token=null,lease_until=null,next_attempt=clock_timestamp()+interval '1 minute' where batch_id=p_request_id and lease_token=p_lease_token;
 return jsonb_build_object('checked',true);
 end if;
 if p_action not in ('manifest','purge','finish','retry') then raise exception 'invalid_request';end if;
 select * into j from private.account_deletion_jobs where request_id=p_request_id for update;
 if not found or j.phase='finished' or j.lease_token is distinct from p_lease_token or j.lease_until<=clock_timestamp() or j.lease_until is null then raise exception 'invalid_lease';end if;
 if p_action='retry' then update private.account_deletion_jobs set lease_token=null,lease_until=null,next_attempt=clock_timestamp()+interval '1 minute',last_error='retry' where request_id=j.request_id;return jsonb_build_object('retry',true);end if;
 if not private.account_deletion_storage_safe() then raise exception 'storage_configuration';end if;
 if p_action='manifest' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into objects from(select * from private.account_deletion_objects(j.user_id) order by bucket_id,name limit 100) x;
 return jsonb_build_object('objects',objects,'phase',j.phase);
 end if;
 if exists(select 1 from private.account_deletion_objects(j.user_id)) then return jsonb_build_object('retry',true);end if;
 if p_action='purge' and j.phase='requested' then
 -- Subtransaction makes timeout/deadlock/serialization rollback ALL erasure,
 -- including tombstones, Auth cascade, audit notes and phase transition.
 begin
 perform set_config('lock_timeout','750ms',true);
 perform 1 from auth.users where id=j.user_id for update;
 perform 1 from public.profiles where id=j.user_id for update;
 -- Serialize target/report/audit races. Implicit hint/FK lock waits are bounded.
 perform 1 from public.short_videos where user_id=j.user_id for update;
 perform 1 from private.wallets where user_id=j.user_id for update;
 perform 1 from public.content_reports where user_id=j.user_id or video_id in(select id from public.short_videos where user_id=j.user_id) for update;
 perform 1 from private.social_reports where user_id=j.user_id or author_id=j.user_id or message_id in(select id from public.social_messages where sender_id=j.user_id) for update;
 if exists(select 1 from private.account_deletion_objects(j.user_id)) or not private.account_deletion_storage_safe() then raise exception 'storage_changed';end if;
 select array_agg(id) into affected from public.social_conversations where j.user_id in(low_id,high_id);
 for op in select a.operation_id from private.support_review_audit a where (a.source='video' and a.report_id in(select id from public.content_reports where user_id=j.user_id or video_id in(select id from public.short_videos where user_id=j.user_id))) or (a.source='social' and a.report_id in(select id from private.social_reports where user_id=j.user_id or author_id=j.user_id or message_id in(select id from public.social_messages where sender_id=j.user_id))) for update loop
 insert into private.support_erased_operations values(private.account_deletion_hash(op::text)) on conflict do nothing;
 perform set_config('kiko.erasure_request',j.request_id::text,true);perform set_config('kiko.erasure_lease',p_lease_token::text,true);
 delete from private.support_review_audit where operation_id=op;
 end loop;
 perform set_config('kiko.erasure_request','',true);perform set_config('kiko.erasure_lease','',true);
 insert into private.commerce_erased_orders select private.account_deletion_hash(id::text),product_id from private.commerce_orders where user_id=j.user_id on conflict do nothing;
 delete from auth.users where id=j.user_id;
 delete from public.social_conversations where id=any(affected) and low_id is null and high_id is null and not exists(select 1 from public.social_messages where conversation_id=social_conversations.id);
 perform private.social_hint(low_id,'messages') from public.social_conversations where id=any(affected) and low_id is not null;
 perform private.social_hint(high_id,'messages') from public.social_conversations where id=any(affected) and high_id is not null;
 update private.account_deletion_jobs set phase='purged' where request_id=j.request_id;
 perform set_config('lock_timeout',saved_timeout,true);
 return jsonb_build_object('phase','purged');
 exception when lock_not_available or deadlock_detected or serialization_failure then
 perform set_config('lock_timeout',saved_timeout,true);
 update private.account_deletion_jobs set next_attempt=clock_timestamp()+interval '1 minute',lease_token=null,lease_until=null,last_error='busy' where request_id=j.request_id;
 return jsonb_build_object('retry',true);
 end;
 end if;
 if p_action='finish' and j.phase='purged' and clock_timestamp()>=j.safety_until and exists(select 1 from private.account_erased_media_keys where owner_hash=private.account_deletion_hash(j.user_id::text)) then
 update private.account_deletion_jobs set phase='finished',user_id=null,lease_token=null,lease_until=null,last_error=null,finished_at=clock_timestamp() where request_id=j.request_id;return jsonb_build_object('finished',true);
 end if;
 update private.account_deletion_jobs set next_attempt=greatest(clock_timestamp()+interval '1 minute',case when phase='purged' then safety_until else clock_timestamp() end),lease_token=null,lease_until=null where request_id=j.request_id;
 return jsonb_build_object('retry',true);
end $$;

create extension if not exists pg_net with schema extensions version '0.20.4';
create function private.account_deletion_tick() returns void language plpgsql security definer set search_path='' as $$ declare token text;begin
 perform private.account_deletion_sweep();
 delete from private.account_deletion_wakes where expires_at<=clock_timestamp();
 delete from private.account_deletion_jobs where phase='finished' and finished_at<clock_timestamp()-interval '7 days';
 if not exists(select 1 from private.account_deletion_jobs where phase<>'finished' and next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp())) and not exists(select 1 from private.account_deletion_media where next_attempt<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp())) then return;end if;
 token:=encode(extensions.gen_random_bytes(32),'hex');
 insert into private.account_deletion_wakes values(extensions.digest(token,'sha256'),clock_timestamp()+interval '2 minutes');
 perform net.http_post(url:='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/account-deletion-worker',headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('token',token),timeout_milliseconds:=55000);
end $$;
-- No assistant cron/extension/ACL changes. Named job is unique and postgres-owned.
select cron.schedule('kiko-account-deletion','* * * * *','select private.account_deletion_tick()');
-- Exact recreated projections: do not depend on default ACLs or private schema USAGE.
revoke all on function private.social_message(uuid,public.social_messages),private.social_conversation(uuid,public.social_conversations) from public,anon,authenticated,service_role;
-- All newly created helper functions are closed, including service direct access.
do $$ declare f record;begin
 for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and (p.proname like 'account_deletion_%' or p.proname like '%_before_deletion' or p.proname='social_available' or p.proname='support_audit_immutable') loop
 execute format('revoke all on function %s from public,anon,authenticated,service_role',f.signature);
 end loop;
end $$;
revoke all on function public.account_deletion_action(uuid,uuid,text,jsonb),public.account_deletion_pending(uuid),public.account_deletion_claim(text),public.account_deletion_step(uuid,uuid,text,jsonb),public.social_action(uuid,uuid,text,jsonb),public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz),public.commerce_settle(uuid,uuid,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.account_deletion_action(uuid,uuid,text,jsonb),public.account_deletion_pending(uuid),public.account_deletion_claim(text),public.account_deletion_step(uuid,uuid,text,jsonb),public.social_action(uuid,uuid,text,jsonb),public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz),public.commerce_settle(uuid,uuid,jsonb,jsonb) to service_role;
