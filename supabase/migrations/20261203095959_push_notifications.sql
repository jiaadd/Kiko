-- Module8. Append-only, default disabled. No provider credentials in PostgreSQL.
create sequence private.push_registration_seq as bigint;
create table private.push_settings(singleton boolean primary key default true check(singleton),enabled boolean not null default false,topic text not null default 'com.kiko.app' check(topic='com.kiko.app'));
insert into private.push_settings(singleton) values(true);
create table private.push_token_fences(token_hash bytea not null,environment text not null check(environment in ('sandbox','production')),last_bound_seq bigint not null default 0,primary key(token_hash,environment));
create table private.push_session_fences(session_id uuid not null references auth.sessions(id) on delete cascade,environment text not null check(environment in ('sandbox','production')),last_bound_seq bigint not null default 0,primary key(session_id,environment));
create table private.push_registration_challenges(request_id uuid primary key,challenge_id uuid not null unique default gen_random_uuid(),issued_seq bigint not null default nextval('private.push_registration_seq'),user_id uuid not null references public.profiles(id) on delete cascade,session_id uuid not null references auth.sessions(id) on delete cascade,token_hash bytea not null,environment text not null check(environment in ('sandbox','production')),created_at timestamptz not null default clock_timestamp(),expires_at timestamptz not null default clock_timestamp()+interval '2 minutes',consumed_version uuid,detach_hash bytea);
create table private.push_devices(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,session_id uuid not null references auth.sessions(id) on delete cascade,token text not null check(token ~ '^([0-9a-f]{2}){1,1024}$'),token_hash bytea not null,environment text not null check(environment in ('sandbox','production')),version uuid not null unique default gen_random_uuid(),detach_hash bytea not null unique,registered_at timestamptz not null default clock_timestamp(),last_seen timestamptz not null default clock_timestamp(),expires_at timestamptz not null default clock_timestamp()+interval '30 days',unique(token_hash,environment),unique(session_id,environment));
create table private.push_events(id uuid primary key default gen_random_uuid(),source_message uuid references public.social_messages(id) on delete cascade,source_notification uuid references public.social_notifications(id) on delete cascade,actor_id uuid not null references public.profiles(id) on delete cascade,recipient_id uuid not null references public.profiles(id) on delete cascade,created_at timestamptz not null default clock_timestamp(),expires_at timestamptz not null default clock_timestamp()+interval '7 days',check(num_nonnulls(source_message,source_notification)=1),unique(source_message,recipient_id),unique(source_notification,recipient_id));
create table private.push_batches(id uuid primary key default gen_random_uuid(),lease_token uuid not null default gen_random_uuid(),lease_until timestamptz not null default clock_timestamp()+interval '120 seconds',finished_at timestamptz);
create table private.push_deliveries(id uuid primary key default gen_random_uuid(),event_id uuid not null references private.push_events(id) on delete cascade,device_id uuid not null references private.push_devices(id) on delete cascade,device_version uuid not null references private.push_devices(version) on delete cascade,expires_at timestamptz not null default clock_timestamp()+interval '5 minutes',due_at timestamptz not null default clock_timestamp(),attempts integer not null default 0,batch_id uuid references private.push_batches(id) on delete set null,lease_until timestamptz,result text check(result in ('accepted','permanent','invalid_token','suppressed','expired')),unique(event_id,device_version));
create index push_delivery_due on private.push_deliveries(due_at) where result is null;
create table private.push_wakes(token_hash bytea primary key,expires_at timestamptz not null);
create index push_challenge_gc on private.push_registration_challenges(created_at);
create index push_event_gc on private.push_events(expires_at);
create index push_device_gc on private.push_devices(expires_at);
-- No policies: all nine tables are closed to client AND service direct DML.
do $$ declare t text;begin
 foreach t in array array['push_settings','push_token_fences','push_session_fences','push_registration_challenges','push_devices','push_events','push_deliveries','push_batches','push_wakes'] loop
 execute format('alter table private.%I owner to postgres',t);
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public,anon,authenticated,service_role',t);
 end loop;
end $$;
alter sequence private.push_registration_seq owner to postgres;
revoke all on sequence private.push_registration_seq from public,anon,authenticated,service_role;
create function private.push_live(u uuid,s uuid) returns boolean language sql stable set search_path='' as $$
 select private.social_live(u,s) and private.account_deletion_identity(u,s);
$$;
-- Live source, unread, both profiles and original source relations: no snapshots.
create function private.push_event_target(e uuid,u uuid) returns jsonb language plpgsql stable set search_path='' as $$
declare x private.push_events;m public.social_messages;c public.social_conversations;n public.social_notifications;begin
 select * into x from private.push_events where id=e and recipient_id=u and expires_at>clock_timestamp();
 if x.id is null or not private.social_available(u) or not private.social_available(x.actor_id) or private.community_blocked(u,x.actor_id) then return null;end if;
 if x.source_message is not null then
 select * into m from public.social_messages where id=x.source_message;select * into c from public.social_conversations where id=m.conversation_id;
 if m.id is null or c.id is null or c.low_id is null or c.high_id is null or u not in (c.low_id,c.high_id) or m.sender_id<>x.actor_id or m.sender_id=u or not private.social_available(c.low_id) or not private.social_available(c.high_id) or private.community_blocked(c.low_id,c.high_id) or exists(select 1 from private.social_reads r where r.conversation_id=c.id and r.user_id=u and (r.read_time,r.read_id)>=(m.created_at,m.id)) then return null;end if;
 return jsonb_build_object('kind','conversation','target_id',c.id);
 end if;
 select * into n from public.social_notifications where id=x.source_notification;
 if n.id is null or n.is_read or n.actor_id<>x.actor_id or not private.social_notification_visible(u,n) then return null;end if;
 return jsonb_build_object('kind',case when n.kind='follow' then 'profile' else 'video' end,'target_id',case when n.kind='follow' then n.actor_id else n.video_id end);
end $$;
create function public.push_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$
declare
    c private.push_registration_challenges;
    d private.push_devices;
    r uuid;
    h bytea;
    dh bytea;
    env text;
    tseq bigint;
    sseq bigint;
    answer jsonb;
begin
    if not private.push_live(p_user_id,p_session_id) then
        raise exception 'invalid_session';
    end if;
    if jsonb_typeof(p_payload) is distinct from 'object' then
        raise exception 'invalid_request';
    end if;
    if p_action='status' then
        if (select count(*) from jsonb_object_keys(p_payload))<>1 or coalesce(p_payload->>'environment','') not in ('sandbox','production')
            then
            raise exception 'invalid_request';
        end if;
        return jsonb_build_object('configured',(select enabled from private.push_settings where singleton),'registered',exists(select
            1 from private.push_devices where session_id=p_session_id and user_id=p_user_id and environment=p_payload->>'environment'
            and expires_at>clock_timestamp()),'registration_id',(select version from private.push_devices where session_id=p_session_id
            and user_id=p_user_id and environment=p_payload->>'environment' and expires_at>clock_timestamp() order by
            registered_at desc limit 1));
    elsif p_action='unregister' then
        if (select count(*) from jsonb_object_keys(p_payload))<>1 or p_payload->>'registration_id' is null then
            raise exception 'invalid_request';
        end if;
        delete from private.push_devices where user_id=p_user_id and session_id=p_session_id and version=(p_payload->>'registration_id')::uuid;
        return jsonb_build_object('unregistered',true);
    elsif p_action='resolve' then
        if (select count(*) from jsonb_object_keys(p_payload))<>1 or p_payload->>'event_id' is null then
            raise exception 'invalid_request';
        end if;
        answer:=private.push_event_target((p_payload->>'event_id')::uuid,p_user_id);
        if answer is null then
            raise exception 'unavailable';
        end if;
        return answer;
    elsif p_action not in ('prepare','register') or p_action is null then
        raise exception 'invalid_request';
    end if;
    if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('request_id','token','environment','challenge_id','detach_token'))
        or (p_action='prepare' and (p_payload ? 'challenge_id' or p_payload ? 'detach_token')) or coalesce(p_payload->>'token','')
        !~ '^([0-9a-f]{2}){1,1024}$' or coalesce(p_payload->>'environment','') not in ('sandbox','production') or p_payload->>'request_id'
        is null then
        raise exception 'invalid_request';
    end if;
    r:=(p_payload->>'request_id')::uuid;
    env:=p_payload->>'environment';
    h:=extensions.digest(p_payload->>'token','sha256');
    -- Shared with actual account-deletion acceptance, then actual Auth row fences.
    perform pg_advisory_xact_lock(hashtextextended('deletion:'||p_user_id::text,8712));
    perform 1 from auth.users where id=p_user_id for key share;
    perform 1 from auth.sessions where id=p_session_id and user_id=p_user_id for key share;
    if not private.push_live(p_user_id,p_session_id) then
        raise exception 'invalid_session';
    end if;
    perform 1 from private.push_settings where singleton and enabled for share;
    if not found then
        raise exception 'push_unavailable';
    end if;
    perform pg_advisory_xact_lock(hashtextextended('push-request:'||r::text,8808));
    select * into c from private.push_registration_challenges where request_id=r for update;
    if c.request_id is not null and (c.user_id<>p_user_id or c.session_id<>p_session_id or c.token_hash<>h or c.environment<>env)
        then
        raise exception 'registration_conflict';
    end if;
    if p_action='prepare' then
        if c.request_id is null then
            insert into private.push_registration_challenges(request_id,user_id,session_id,token_hash,environment) values(r,p_user_id,p_session_id,h,env)
                returning * into c;
        elsif c.expires_at<=clock_timestamp() or c.consumed_version is not null then
            raise exception 'registration_conflict';
        end if;
        return jsonb_build_object('challenge_id',c.challenge_id,'expires_at',c.expires_at);
    end if;
    if coalesce(p_payload->>'detach_token','') !~ '^[0-9a-f]{64}$' or p_payload->>'challenge_id' is null then
        raise exception 'invalid_request';
    end if;
    dh:=extensions.digest(p_payload->>'detach_token','sha256');
    if c.request_id is null or c.challenge_id<>(p_payload->>'challenge_id')::uuid or c.created_at<=clock_timestamp()-interval
        '48 hours' then
        raise exception 'registration_conflict';
    end if;
    -- Always token then session fence. Row/deletion contention fails closed within750ms.
    insert into private.push_token_fences(token_hash,environment) values(h,env) on conflict do nothing;
    select last_bound_seq into tseq from private.push_token_fences where token_hash=h and environment=env for update;
    insert into private.push_session_fences(session_id,environment) values(p_session_id,env) on conflict do nothing;
    select last_bound_seq into sseq from private.push_session_fences where session_id=p_session_id and environment=env
        for update;
    if c.consumed_version is not null then
        if c.detach_hash=dh and exists(select 1 from private.push_devices where version=c.consumed_version and user_id=p_user_id
            and session_id=p_session_id and token_hash=h and environment=env and detach_hash=dh and expires_at>clock_timestamp())
            then
            return jsonb_build_object('registration_id',c.consumed_version);
        end if;
        raise exception 'registration_conflict';
    end if;
    if c.expires_at<=clock_timestamp() or c.issued_seq<=tseq or c.issued_seq<=sseq then
        raise exception 'registration_conflict';
    end if;
    if exists(select 1 from private.push_registration_challenges where detach_hash=dh) then
        raise exception 'registration_conflict';
    end if;
    delete from private.push_devices where environment=env and (token_hash=h or session_id=p_session_id);
    insert into private.push_devices(user_id,session_id,token,token_hash,environment,detach_hash) values(p_user_id,p_session_id,p_payload->>'token',h,env,dh)
        returning * into d;
    update private.push_token_fences set last_bound_seq=c.issued_seq where token_hash=h and environment=env;
    update private.push_session_fences set last_bound_seq=c.issued_seq where session_id=p_session_id and environment=env;
    update private.push_registration_challenges set consumed_version=d.version,detach_hash=dh where request_id=r;
    if not private.push_live(p_user_id,p_session_id) then
        raise exception 'invalid_session';
    end if;
    return jsonb_build_object('registration_id',d.version);
exception
    when invalid_text_representation then
        raise exception 'invalid_request';
    when unique_violation or lock_not_available or deadlock_detected or serialization_failure then
        raise exception 'registration_conflict';
end $$;
create function public.push_detach(p_token text) returns jsonb language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$ begin
 if p_token is null or p_token !~ '^[0-9a-f]{64}$' then raise exception 'invalid_request';end if;
 -- Capability never changes on a binding; replacement has a new version/hash.
 delete from private.push_devices where detach_hash=extensions.digest(p_token,'sha256');
 return jsonb_build_object('detached',true);
exception when lock_not_available or deadlock_detected or serialization_failure then raise exception 'push_unavailable';
end $$;
create function public.push_configure(p_enabled boolean) returns jsonb language plpgsql security definer set search_path='' as $$ begin
 if p_enabled is null then raise exception 'invalid_request';end if;
 update private.push_settings set enabled=p_enabled where singleton;return jsonb_build_object('enabled',p_enabled,'topic','com.kiko.app');
end $$;
create function private.push_source_insert() returns trigger language plpgsql security definer set search_path='' as $$
declare u uuid;a uuid;e uuid;begin
 if not exists(select 1 from private.push_settings where singleton and enabled) then return new;end if;
 if tg_table_name='social_messages' then
 a:=new.sender_id;select case when low_id=a then high_id else low_id end into u from public.social_conversations where id=new.conversation_id and a in (low_id,high_id);
 else a:=new.actor_id;u:=new.user_id;end if;
 if u is null or u=a or not private.social_available(u) or not private.social_available(a) or private.community_blocked(u,a) or not exists(select 1 from private.push_devices d where d.user_id=u and d.expires_at>clock_timestamp() and private.push_live(d.user_id,d.session_id)) then return new;end if;
 if tg_table_name='social_messages' then
 insert into private.push_events(source_message,actor_id,recipient_id) values(new.id,a,u) on conflict(source_message,recipient_id) do nothing returning id into e;
 else
 if new.is_read or not private.social_notification_visible(u,new) then return new;end if;
 insert into private.push_events(source_notification,actor_id,recipient_id) values(new.id,a,u) on conflict(source_notification,recipient_id) do nothing returning id into e;
 end if;
 if e is null then return new;end if;
 if private.push_event_target(e,u) is null then delete from private.push_events where id=e;return new;end if;
 insert into private.push_deliveries(event_id,device_id,device_version) select e,id,version from private.push_devices d where user_id=u and expires_at>clock_timestamp() and private.push_live(user_id,session_id) on conflict do nothing;
 return new;
end $$;
create trigger push_message_insert after insert on public.social_messages for each row execute function private.push_source_insert();
create trigger push_notification_insert after insert on public.social_notifications for each row execute function private.push_source_insert();
create function public.push_claim(p_token text) returns jsonb language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$
declare b private.push_batches;ids jsonb;begin
 if p_token is null or p_token !~ '^[0-9a-f]{64}$' then raise exception 'invalid_wake';end if;
 delete from private.push_wakes where token_hash=extensions.digest(p_token,'sha256') and expires_at>clock_timestamp();if not found then raise exception 'invalid_wake';end if;
 if not exists(select 1 from private.push_settings where singleton and enabled) then return null;end if;
 insert into private.push_batches default values returning * into b;
 with due as (select id from private.push_deliveries where result is null and due_at<=clock_timestamp() and expires_at>clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp()) order by due_at,id limit 100 for update skip locked), leased as (update private.push_deliveries d set batch_id=b.id,lease_until=b.lease_until,attempts=attempts+1 from due where d.id=due.id returning d.id)
 select coalesce(jsonb_agg(id),'[]'::jsonb) into ids from leased;
 return jsonb_build_object('batch_id',b.id,'lease_token',b.lease_token,'delivery_ids',ids);
end $$;
create function public.push_step(p_batch_id uuid,p_lease_token uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$
declare b private.push_batches;d private.push_deliveries;v private.push_devices;e private.push_events;o text;stamp numeric;begin
 select * into b from private.push_batches where id=p_batch_id and lease_token=p_lease_token and lease_until>clock_timestamp() and finished_at is null for update;
 if b.id is null then raise exception 'invalid_wake';end if;
 if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'invalid_request';end if;
 if p_action='finish' then
 if p_payload<>'{}'::jsonb then raise exception 'invalid_request';end if;
 update private.push_deliveries set lease_until=null,batch_id=null,due_at=greatest(due_at,clock_timestamp()+interval '30 seconds') where batch_id=b.id and result is null;
 update private.push_batches set finished_at=clock_timestamp() where id=b.id;return jsonb_build_object('finished',true);
 end if;
 if p_action not in ('manifest','result') or p_action is null or p_payload->>'delivery_id' is null or exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('delivery_id','outcome','invalidated_at')) or (p_action='manifest' and (select count(*) from jsonb_object_keys(p_payload))<>1) then raise exception 'invalid_request';end if;
 select * into d from private.push_deliveries where id=(p_payload->>'delivery_id')::uuid and batch_id=b.id and lease_until>clock_timestamp() and result is null for update;
 -- A cascade during a batch does not invalidate its independent anchor.
 if d.id is null then return null;end if;
 if p_action='manifest' then
 select * into v from private.push_devices where id=d.device_id and version=d.device_version;select * into e from private.push_events where id=d.event_id;
 if d.expires_at<=clock_timestamp() or v.id is null or v.expires_at<=clock_timestamp() or not private.push_live(v.user_id,v.session_id) or not exists(select 1 from private.push_settings where singleton and enabled) or e.recipient_id is distinct from v.user_id or private.push_event_target(e.id,v.user_id) is null then
 update private.push_deliveries set result='suppressed' where id=d.id;return null;end if;
 return jsonb_build_object('delivery_id',d.id,'event_id',e.id,'version',v.version,'token',v.token,'environment',v.environment,'expires_at',d.expires_at);
 end if;
 o:=p_payload->>'outcome';if o is null or o not in ('accepted','retry','permanent','invalid_token','unregistered') then raise exception 'invalid_request';end if;
 if (o='unregistered' and (jsonb_typeof(p_payload->'invalidated_at') is distinct from 'number' or (p_payload->>'invalidated_at')::numeric<=0)) or (o<>'unregistered' and p_payload ? 'invalidated_at') then raise exception 'invalid_request';end if;
 if o='retry' then update private.push_deliveries set due_at=clock_timestamp()+make_interval(secs=>least(60,5*power(2,least(attempts,4))::int)),lease_until=null,batch_id=null,result=case when expires_at<=clock_timestamp() then 'expired' else null end where id=d.id;
 elsif o in ('invalid_token','unregistered') then
 if o='unregistered' then stamp:=(p_payload->>'invalidated_at')::numeric;end if;
 delete from private.push_devices where id=d.device_id and version=d.device_version and (o='invalid_token' or extract(epoch from registered_at)*1000<=stamp);
 update private.push_deliveries set result='invalid_token' where id=d.id;
 else update private.push_deliveries set result=o where id=d.id;end if;
 return jsonb_build_object('recorded',true);
exception when invalid_text_representation or numeric_value_out_of_range then raise exception 'invalid_request';
end $$;
-- Bounded parent-row GC (<=1000/class/tick); FK cascades erase dependent rows.
create function private.push_tick() returns void language plpgsql security definer set search_path='' set lock_timeout='750ms' as $$ declare token text;begin
 if not pg_try_advisory_xact_lock(hashtextextended('push-tick',8808)) then return;end if;
 -- First remove at most1000 dependents; GC parents only when childless, so
 -- their CASCADEs cannot turn this into an unlimited per-class cleanup.
 delete from private.push_deliveries where id in(select d.id from private.push_deliveries d join private.push_devices v on v.id=d.device_id join private.push_events e on e.id=d.event_id where d.expires_at<=clock_timestamp() or e.expires_at<=clock_timestamp() or v.expires_at<=clock_timestamp() or not private.push_live(v.user_id,v.session_id) order by d.expires_at limit 1000);
 delete from private.push_events e where id in(select x.id from private.push_events x where x.expires_at<=clock_timestamp() and not exists(select 1 from private.push_deliveries d where d.event_id=x.id) order by x.expires_at limit 1000);
 delete from private.push_registration_challenges where request_id in(select request_id from private.push_registration_challenges where created_at<=clock_timestamp()-interval '48 hours' order by created_at limit 1000);
 delete from private.push_devices v where id in(select x.id from private.push_devices x where (x.expires_at<=clock_timestamp() or not private.push_live(x.user_id,x.session_id)) and not exists(select 1 from private.push_deliveries d where d.device_id=x.id) order by x.expires_at limit 1000);
 delete from private.push_wakes where token_hash in(select token_hash from private.push_wakes where expires_at<=clock_timestamp() limit 1000);
 delete from private.push_batches b where id in(select x.id from private.push_batches x where (x.lease_until<=clock_timestamp() or x.finished_at is not null) and not exists(select 1 from private.push_deliveries d where d.batch_id=x.id) order by x.lease_until limit 1000);
 if not exists(select 1 from private.push_settings where singleton and enabled) or not exists(select 1 from private.push_deliveries where result is null and expires_at>clock_timestamp() and due_at<=clock_timestamp() and (lease_until is null or lease_until<=clock_timestamp())) then return;end if;
 token:=encode(extensions.gen_random_bytes(32),'hex');insert into private.push_wakes values(extensions.digest(token,'sha256'),clock_timestamp()+interval '2 minutes');
 perform net.http_post(url:='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/push-worker',headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('token',token),timeout_milliseconds:=55000);
end $$;
-- Existing pg_cron/pg_net versions and cron jobs remain unchanged.
select cron.schedule('kiko-push-dispatch','* * * * *','select private.push_tick()');
do $$ declare f record;begin
 for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('private','public') and p.proname like 'push_%' loop
 execute format('alter function %s owner to postgres',f.signature);
 execute format('revoke all on function %s from public,anon,authenticated,service_role',f.signature);
 end loop;
end $$;
grant execute on function public.push_action(uuid,uuid,text,jsonb),public.push_detach(text),public.push_claim(text),public.push_step(uuid,uuid,text,jsonb),public.push_configure(boolean) to service_role;
