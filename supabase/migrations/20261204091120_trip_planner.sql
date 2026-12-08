-- One private structured Trip Planner. Existing chat/publishing/catalog unchanged.
alter table private.diamond_ledger drop constraint diamond_ledger_kind_check;
alter table private.diamond_ledger add constraint diamond_ledger_kind_check check(kind in ('checkin','reserve','commit','release','purchase','refund','refund_reversal','ai_reserve','ai_commit','ai_release','promotional','trip_reserve','trip_commit','trip_release'));

create function private.trip_draft_valid(d jsonb) returns boolean language plpgsql immutable set search_path='' as $$
begin
 if jsonb_typeof(d) is distinct from 'object' then return false;end if;
 if not (d ?& array['destination','days','budget_usd','style','preferences']) or d-array['destination','days','budget_usd','style','preferences']<>'{}' then return false;end if;
 return jsonb_typeof(d->'destination')='string' and char_length(btrim(d->>'destination')) between 2 and 80
 and jsonb_typeof(d->'days')='number' and d->>'days' ~ '^[1-7]$'
 and jsonb_typeof(d->'budget_usd')='number' and d->>'budget_usd' ~ '^([1-9][0-9]{0,4}|100000)$'
 and jsonb_typeof(d->'style')='string' and d->>'style' in ('relaxed','culture','food','adventure')
 and jsonb_typeof(d->'preferences')='string' and char_length(btrim(d->>'preferences'))<=500;
end $$;
create function private.trip_document_valid(d jsonb,expected_days integer) returns boolean language plpgsql immutable set search_path='' as $$
declare item jsonb;k text;n integer:=0;ids text[]:=array[]::text[];begin
 if jsonb_typeof(d) is distinct from 'object' or expected_days is null or expected_days not between 1 and 7 or octet_length(d::text)>24576 then return false;end if;
 if not(d ?& array['title','budget_summary','days','packing']) or d-array['title','budget_summary','days','packing']<>'{}' then return false;end if;
 if jsonb_typeof(d->'title') is distinct from 'string' or char_length(btrim(d->>'title')) not between 1 and 100 or char_length(d->>'title')>100 or jsonb_typeof(d->'budget_summary') is distinct from 'string' or char_length(btrim(d->>'budget_summary')) not between 1 and 1000 or char_length(d->>'budget_summary')>1000 then return false;end if;
 if jsonb_typeof(d->'days') is distinct from 'array' or jsonb_typeof(d->'packing') is distinct from 'array' then return false;end if;
 if jsonb_array_length(d->'days')<>expected_days or jsonb_array_length(d->'packing') not between 1 and 20 then return false;end if;
 for item in select value from jsonb_array_elements(d->'days') loop
 n:=n+1;if jsonb_typeof(item) is distinct from 'object' then return false;end if;
 if not(item ?& array['day','morning','afternoon','evening','transport']) or item-array['day','morning','afternoon','evening','transport']<>'{}' or item->'day' is distinct from to_jsonb(n) then return false;end if;
 foreach k in array array['morning','afternoon','evening','transport'] loop
 if jsonb_typeof(item->k) is distinct from 'string' or char_length(btrim(item->>k)) not between 3 and 600 or char_length(item->>k)>600 then return false;end if;
 end loop;end loop;
 for item in select value from jsonb_array_elements(d->'packing') loop
 if jsonb_typeof(item) is distinct from 'object' then return false;end if;
 if not(item ?& array['id','text','packed']) or item-array['id','text','packed']<>'{}' or jsonb_typeof(item->'id') is distinct from 'string' or item->>'id' !~ '^item-([1-9]|1[0-9]|20)$' or item->>'id'=any(ids) or jsonb_typeof(item->'text') is distinct from 'string' or char_length(btrim(item->>'text')) not between 1 and 160 or char_length(item->>'text')>160 or jsonb_typeof(item->'packed') is distinct from 'boolean' then return false;end if;
 ids:=array_append(ids,item->>'id');end loop;
 return true;
end $$;
create table private.trips (
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 destination text not null,day_count integer not null check(day_count between 1 and 7),document jsonb not null,
 revision integer not null default 1 check(revision>0),created_at timestamptz not null default clock_timestamp(),updated_at timestamptz not null default clock_timestamp(),
 check(private.trip_document_valid(document,day_count))
);
create index trips_owner_page on private.trips(user_id,created_at desc,id desc);
create table private.trip_requests (
 user_id uuid not null references public.profiles(id) on delete cascade,request_id uuid not null,
 draft jsonb,payload_hash bytea not null,trip_id uuid references private.trips(id) on delete set null,
 status text not null default 'pending' check(status in ('pending','completed','failed')),error_code text,
 created_at timestamptz not null default clock_timestamp(),completed_at timestamptz,
 session_id uuid not null,token_expires_at timestamptz not null,consent_version text not null check(consent_version='siliconflow-v1'),
 fence uuid not null default gen_random_uuid(),expires_at timestamptz not null default clock_timestamp()+interval '180 seconds',
 primary key(user_id,request_id),check(draft is null or private.trip_draft_valid(draft)),
 check((status='pending' and draft is not null and trip_id is null and completed_at is null and error_code is null) or (status='completed' and completed_at is not null and error_code is null) or (status='failed' and trip_id is null and completed_at is not null and error_code is not null))
);
create unique index trip_one_pending on private.trip_requests(user_id) where status='pending';
create index trip_requests_expiry on private.trip_requests(expires_at,user_id) where status='pending';
create index trip_requests_trip on private.trip_requests(trip_id) where trip_id is not null;
create table private.trip_edits (
 user_id uuid not null references public.profiles(id) on delete cascade,operation_id uuid not null,
 trip_id uuid not null references private.trips(id) on delete cascade,payload_hash bytea not null,applied_revision integer not null,
 primary key(user_id,operation_id)
);
create index trip_edits_trip on private.trip_edits(trip_id);
do $$ declare t text;begin foreach t in array array['trips','trip_requests','trip_edits'] loop
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;end $$;
create function private.trip_request(r private.trip_requests) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('request_id',r.request_id,'status',r.status,'error_code',r.error_code,'trip_id',r.trip_id,'draft',r.draft,'created_at',r.created_at,'deleted',r.status='completed' and r.trip_id is null);
$$;
create function private.trip_value(t private.trips) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',t.id,'destination',t.destination,'day_count',t.day_count,'document',t.document,'revision',t.revision,'created_at',t.created_at,'updated_at',t.updated_at);
$$;
create function private.trip_expire(u uuid) returns void language plpgsql security definer set search_path='' as $$
declare r private.trip_requests;reason text;begin
 perform 1 from private.wallets where user_id=u for update skip locked;if not found then return;end if;
 for r in select * from private.trip_requests where user_id=u and status='pending' for update loop
 reason:=case when r.expires_at<=clock_timestamp() then 'request_expired'
 when not private.social_live(u,r.session_id) or r.token_expires_at<=clock_timestamp() then 'invalid_session'
 when not exists(select 1 from private.ai_consents where user_id=u and accepted and version=r.consent_version) then 'consent_required' end;
 if reason is not null then
 update private.trip_requests set status='failed',error_code=reason,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=u and request_id=r.request_id and status='pending' and fence=r.fence;
 if found then update private.wallets set available=available+20,reserved=reserved-20 where user_id=u;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'trip:'||r.request_id||':release','trip_release',20);end if;end if;
 end loop;
end $$;
create function private.trip_reap() returns void language plpgsql security definer set search_path='' as $$
declare u uuid;begin for u in select user_id from private.trip_requests where status='pending' and expires_at<=clock_timestamp() order by expires_at limit 100 loop perform private.trip_expire(u);end loop;end $$;
-- Revocation through the existing chat permission must fence pending trips in the
-- same transaction. Reaccepting later can never revive that original request.
create function private.trip_consent_changed() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not new.accepted or new.version<>'siliconflow-v1' then
  -- The shared assistant facade already uses wallet-first locking. Wait here too
  -- so a trusted direct consent update cannot silently skip invalidation.
  perform 1 from private.wallets where user_id=new.user_id for update;
  perform private.trip_expire(new.user_id);
 end if;
 return new;
end $$;
create trigger trip_consent_changed after insert or update of accepted,version on private.ai_consents for each row execute function private.trip_consent_changed();
create function public.trip_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}',p_provider_ready boolean default false,p_token_expires timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.trip_requests;t private.trips;e private.trip_edits;d jsonb;h bytea;items jsonb:='[]';tail jsonb;n integer:=0;lim integer;ct timestamptz;ci uuid;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'invalid_request';end if;
 insert into private.wallets(user_id) values(p_user_id) on conflict do nothing;
 perform 1 from private.wallets where user_id=p_user_id for update;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 perform private.trip_expire(p_user_id);
 if p_action='bootstrap' then
 select * into r from private.trip_requests where user_id=p_user_id and status='pending';
 return jsonb_build_object('wallet',private.community_wallet(p_user_id),'price',20,'provider','SiliconFlow','provider_ready',p_provider_ready,'consent_version','siliconflow-v1','consent_accepted',coalesce((select accepted from private.ai_consents where user_id=p_user_id and version='siliconflow-v1'),false),'pending_request',case when r.request_id is not null then private.trip_request(r) end);
 elsif p_action='generate' then
 d:=p_payload->'draft';if not coalesce(private.trip_draft_valid(d),false) or p_payload->>'request_id' is null then raise exception 'invalid_request';end if;
 d:=jsonb_set(jsonb_set(d,'{destination}',to_jsonb(btrim(d->>'destination'))),'{preferences}',to_jsonb(btrim(d->>'preferences')));
 h:=sha256(convert_to(d::text,'UTF8'));
 select * into r from private.trip_requests where user_id=p_user_id and request_id=(p_payload->>'request_id')::uuid;
 if found then if r.payload_hash<>h then raise exception 'request_conflict';end if;return jsonb_build_object('request',private.trip_request(r),'wallet',private.community_wallet(p_user_id));end if;
 if not exists(select 1 from private.ai_consents where user_id=p_user_id and accepted and version='siliconflow-v1') then raise exception 'consent_required';end if;
 if not coalesce(p_provider_ready,false) then raise exception 'provider_unavailable';end if;
 if p_token_expires is null or p_token_expires<=clock_timestamp() then raise exception 'invalid_session';end if;
 if exists(select 1 from private.trip_requests where user_id=p_user_id and status='pending') then raise exception 'request_in_progress';end if;
 if (select available from private.wallets where user_id=p_user_id)<20 then raise exception 'insufficient_diamonds';end if;
 insert into private.trip_requests(user_id,request_id,draft,payload_hash,session_id,token_expires_at,consent_version) values(p_user_id,(p_payload->>'request_id')::uuid,d,h,p_session_id,p_token_expires,'siliconflow-v1') returning * into r;
 update private.wallets set available=available-20,reserved=reserved+20 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'trip:'||r.request_id||':reserve','trip_reserve',20);
 return jsonb_build_object('request',private.trip_request(r),'wallet',private.community_wallet(p_user_id),'_work',jsonb_build_object('fence',r.fence,'draft',r.draft));
 elsif p_action='status' then
 select * into r from private.trip_requests where user_id=p_user_id and request_id=(p_payload->>'request_id')::uuid;if not found then raise exception 'not_found';end if;
 return jsonb_build_object('request',private.trip_request(r),'wallet',private.community_wallet(p_user_id));
 elsif p_action='trips' then
 lim:=coalesce((p_payload->>'limit')::integer,20);if lim not between 1 and 20 then raise exception 'invalid_request';end if;
 ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;
 if (ct is null)<>(ci is null) then raise exception 'invalid_request';end if;
 for t in select * from private.trips where user_id=p_user_id and (ct is null or (created_at,id)<(ct,ci)) order by created_at desc,id desc limit lim+1 loop
 n:=n+1;if n>lim then return jsonb_build_object('items',items,'next_cursor',tail);end if;
 items:=items||jsonb_build_array(jsonb_build_object('id',t.id,'title',t.document->>'title','destination',t.destination,'day_count',t.day_count,'created_at',t.created_at));tail:=jsonb_build_object('timestamp',t.created_at,'id',t.id);
 end loop;return jsonb_build_object('items',items,'next_cursor',null);
 elsif p_action in ('trip','update_trip','delete_trip') then
 select * into t from private.trips where user_id=p_user_id and id=(p_payload->>'trip_id')::uuid for update;
 if not found then if p_action='delete_trip' then return jsonb_build_object('ok',true);end if;raise exception 'not_found';end if;
 if p_action='trip' then return jsonb_build_object('trip',private.trip_value(t));end if;
 if p_action='delete_trip' then
 update private.trip_requests set draft=null where user_id=p_user_id and trip_id=t.id;
 delete from private.trips where user_id=p_user_id and id=t.id;return jsonb_build_object('ok',true);
 end if;
 if not coalesce(private.trip_document_valid(p_payload->'document',t.day_count),false) or p_payload->>'operation_id' is null or coalesce((p_payload->>'revision')::integer,0)<1 then raise exception 'invalid_request';end if;
 h:=sha256(convert_to(p_payload::text,'UTF8'));
 select * into e from private.trip_edits where user_id=p_user_id and operation_id=(p_payload->>'operation_id')::uuid;
 if found then if e.payload_hash<>h or e.trip_id<>t.id then raise exception 'edit_conflict';end if;return jsonb_build_object('trip',private.trip_value(t),'applied_revision',e.applied_revision);end if;
 if t.revision<>(p_payload->>'revision')::integer then raise exception 'revision_conflict';end if;
 update private.trips set document=p_payload->'document',revision=revision+1,updated_at=clock_timestamp() where user_id=p_user_id and id=t.id returning * into t;
 insert into private.trip_edits values(p_user_id,(p_payload->>'operation_id')::uuid,t.id,h,t.revision);
 return jsonb_build_object('trip',private.trip_value(t),'applied_revision',t.revision);
 end if;raise exception 'invalid_request';
end $$;
create function public.trip_finish(p_user_id uuid,p_request_id uuid,p_fence uuid,p_document jsonb default null,p_error text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.trip_requests;t private.trips;reason text;begin
 perform 1 from private.wallets where user_id=p_user_id for update;
 select * into r from private.trip_requests where user_id=p_user_id and request_id=p_request_id for update;if not found then raise exception 'not_found';end if;
 if r.status='pending' and r.fence=p_fence then
 reason:=case when r.expires_at<=clock_timestamp() then 'request_expired'
 when not private.social_live(p_user_id,r.session_id) or r.token_expires_at<=clock_timestamp() then 'invalid_session'
 when not exists(select 1 from private.ai_consents where user_id=p_user_id and accepted and version=r.consent_version) then 'consent_required'
 when p_error is not null or not coalesce(private.trip_document_valid(p_document,(r.draft->>'days')::integer),false) then 'generation_failed' end;
 if reason is null then
 insert into private.trips(user_id,destination,day_count,document) values(p_user_id,r.draft->>'destination',(r.draft->>'days')::integer,p_document) returning * into t;
 update private.trip_requests set status='completed',trip_id=t.id,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=p_user_id and request_id=p_request_id;
 update private.wallets set reserved=reserved-20 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'trip:'||p_request_id||':commit','trip_commit',20);
 else
 update private.trip_requests set status='failed',error_code=reason,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=p_user_id and request_id=p_request_id;
 update private.wallets set available=available+20,reserved=reserved-20 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'trip:'||p_request_id||':release','trip_release',20);
 end if;end if;
 if not private.social_live(p_user_id,r.session_id) or r.token_expires_at<=clock_timestamp() then return jsonb_build_object('_invalid_session',true);end if;
 select * into r from private.trip_requests where user_id=p_user_id and request_id=p_request_id;
 return jsonb_build_object('request',private.trip_request(r),'wallet',private.community_wallet(p_user_id));
end $$;
revoke all on function private.trip_draft_valid(jsonb),private.trip_document_valid(jsonb,integer),private.trip_request(private.trip_requests),private.trip_value(private.trips),private.trip_expire(uuid),private.trip_reap(),private.trip_consent_changed() from public,anon,authenticated;
revoke all on function public.trip_action(uuid,uuid,text,jsonb,boolean,timestamptz),public.trip_finish(uuid,uuid,uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.trip_action(uuid,uuid,text,jsonb,boolean,timestamptz),public.trip_finish(uuid,uuid,uuid,jsonb,text) to service_role;
select cron.schedule('kiko-trip-expiry','* * * * *','select private.trip_reap()');

-- Help copy follows the same provider, fields and prices shown before generation.
do $$ begin
 if to_regclass('private.support_settings') is not null then
  update private.support_settings set faqs=(
   select coalesce(jsonb_agg(case when value->>'id'='ai' then jsonb_build_object('id','ai','title','How does AI sharing work?','body','You must be 18 or older and allow sharing with SiliconFlow for processing in China. Chat sends your question and up to six recent completed question/reply pairs; a saved reply costs 5 Diamonds. Trip Planner sends the city, duration, USD budget, travel style and optional preferences; a saved complete plan costs 20 Diamonds. Stop future sharing in AI data sharing. Saved chats and trips remain readable. Check status after an interruption before retrying the original request.') else value end order by ord),'[]'::jsonb)
   from jsonb_array_elements(faqs) with ordinality as x(value,ord)
  ) where singleton;
  update private.support_settings set faqs=faqs||jsonb_build_array(jsonb_build_object('id','trips','title','Where are my saved trips?','body','Open Me > My Trips, or AI > Trip Planner > My Trips. Viewing, manual editing, packing-checklist updates and deletion are free. Generate a complete saved plan for 20 Diamonds. Failed generation releases the reservation; refund debt is repaid first. Deleting a saved plan does not refund the generation cost. AI plans are suggestions, not bookings; verify current details before travel.'))
  where singleton and not exists(select 1 from jsonb_array_elements(faqs) as x(value) where value->>'id'='trips');
 end if;
end $$;
