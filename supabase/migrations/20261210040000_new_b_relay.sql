-- Additive, local-development B relay only. Existing production endpoints never read these tables.
-- This follows the existing routing migration's local filename (20261210030000).
-- Remote migration version is assigned by the authorized Supabase management deployment.
create table private.local_b_relay_orders (
  id uuid primary key default gen_random_uuid(),
  -- Retain the ownership tombstone after Auth account deletion; deletion must not free a transaction for reuse.
  user_id uuid not null,
  accepted_session_id uuid not null,
  bundle_id text not null check (bundle_id='im.seex.sao2'),
  environment text not null check (environment in ('Sandbox','Production')),
  order_code text not null check (length(btrim(order_code))>0 and length(order_code)<=512),
  product_id text not null check (length(btrim(product_id))>0 and length(product_id)<=255),
  transaction_id text not null check (transaction_id ~ '^[0-9]{1,64}$'),
  app_version text not null check (length(btrim(app_version))>0 and length(app_version)<=64),
  device_no text not null check (device_no ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'),
  payload_sha256 bytea not null check (octet_length(payload_sha256)=32),
  upstream_envelope jsonb not null check (
    jsonb_typeof(upstream_envelope)='object'
    and upstream_envelope ?& array['lg3m7f8d','g51usk3ix9','fnpwczue','jopqqh4z','z3xe7ik0y0']
    and (upstream_envelope - array['lg3m7f8d','g51usk3ix9','fnpwczue','jopqqh4z','z3xe7ik0y0'])='{}'::jsonb
    and upstream_envelope->>'lg3m7f8d'=app_version and upstream_envelope->>'g51usk3ix9'=device_no
    and upstream_envelope->>'fnpwczue'=transaction_id and upstream_envelope->>'z3xe7ik0y0'=order_code
    and jsonb_typeof(upstream_envelope->'jopqqh4z')='string'
    and length(upstream_envelope->>'jopqqh4z') between 4 and 2800000
    and length(upstream_envelope->>'jopqqh4z') % 4=0
    and (upstream_envelope->>'jopqqh4z') ~ '^[A-Za-z0-9+/]*={0,2}$'
    and extensions.digest(upstream_envelope->>'jopqqh4z','sha256')=payload_sha256
  ),
  status text not null default 'pending' check (status in ('pending','reserved','sending','confirmed','rejected','unknown','retry_exhausted')),
  next_attempt_at timestamptz not null default clock_timestamp(),
  lease_id uuid,
  lease_until timestamptz,
  safe_retry_count integer not null default 0 check (safe_retry_count>=0),
  claim_count integer not null default 0 check (claim_count>=0),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  unique(bundle_id,environment,order_code),
  unique(bundle_id,environment,transaction_id)
);
create index local_b_relay_due on private.local_b_relay_orders(next_attempt_at) where status='pending';
create index local_b_relay_leases on private.local_b_relay_orders(lease_until) where status in ('reserved','sending');

create table private.local_b_relay_attempts (
  registration_id uuid not null references private.local_b_relay_orders(id),
  lease_id uuid not null,
  status text not null check (status in ('reserved','sending','confirmed','rejected','unknown','not_started')),
  reserved_at timestamptz not null default clock_timestamp(),
  started_at timestamptz,
  completed_at timestamptz,
  http_status integer check (http_status between 100 and 599),
  business_code integer,
  reason text check (reason in ('worker_not_started','worker_result_missing','upstream_result','operator_reconciliation')),
  primary key(registration_id,lease_id)
);
create table private.local_b_relay_wakes (
  token_hash bytea primary key check (octet_length(token_hash)=32),
  expires_at timestamptz not null
);
create table private.local_b_relay_reconciliations (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references private.local_b_relay_orders(id),
  lease_id uuid,
  resolution text not null check (resolution in ('confirmed','rejected','not_delivered')),
  -- Operator reference to independent delivery evidence; never store receipts or credentials here.
  evidence_reference text not null check (length(btrim(evidence_reference)) between 1 and 1000),
  created_at timestamptz not null default clock_timestamp()
);

alter table private.local_b_relay_orders enable row level security;
alter table private.local_b_relay_attempts enable row level security;
alter table private.local_b_relay_wakes enable row level security;
alter table private.local_b_relay_reconciliations enable row level security;
revoke all on private.local_b_relay_orders,private.local_b_relay_attempts,private.local_b_relay_wakes,private.local_b_relay_reconciliations from public,anon,authenticated,service_role;
grant usage on schema private to service_role;
grant select,insert on private.local_b_relay_orders to service_role;
-- The runtime cannot reassign a persisted owner, order, SKU, Apple transaction or frozen receipt.
grant update(status,next_attempt_at,lease_id,lease_until,safe_retry_count,claim_count,updated_at) on private.local_b_relay_orders to service_role;
grant select,insert,update on private.local_b_relay_attempts to service_role;
grant select,insert,delete on private.local_b_relay_wakes to service_role;
grant select,insert on private.local_b_relay_reconciliations to service_role;

create function public.local_b_relay_accept(
  p_user_id uuid,p_session_id uuid,p_bundle_id text,p_app_version text,p_device_no text,
  p_order_code text,p_product_id text,p_transaction_id text,p_payload text,p_environment text
) returns jsonb language plpgsql security invoker set search_path='' as $$
declare
  route jsonb;
  saved private.local_b_relay_orders%rowtype;
  envelope jsonb;
  inserted boolean;
begin
  -- Recheck the live server route atomically with persistence; caller-supplied metadata is never authority.
  route:=public.qa_entry_route(p_user_id,p_session_id,p_bundle_id);
  if route->>'environment' is distinct from 'qa' or route->>'variant' is distinct from 'b' then
    raise exception 'entry_not_allowed' using errcode='42501'; end if;
  if p_app_version is null or length(btrim(p_app_version)) not between 1 and 64
    or p_device_no is null or p_device_no !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or p_order_code is null or length(btrim(p_order_code))=0 or length(p_order_code)>512
    or p_product_id is null or length(btrim(p_product_id))=0 or length(p_product_id)>255
    or p_transaction_id is null or p_transaction_id !~ '^[0-9]{1,64}$'
    or p_payload is null or length(p_payload) not between 4 and 2800000 or length(p_payload)%4<>0
    or p_payload !~ '^[A-Za-z0-9+/]*={0,2}$' or p_environment is null or p_environment not in ('Sandbox','Production') then
    raise exception 'invalid_request' using errcode='22023'; end if;
  envelope:=jsonb_build_object('lg3m7f8d',p_app_version,'g51usk3ix9',p_device_no,
    'fnpwczue',p_transaction_id,'jopqqh4z',p_payload,'z3xe7ik0y0',p_order_code);
  insert into private.local_b_relay_orders(user_id,accepted_session_id,bundle_id,environment,order_code,product_id,
    transaction_id,app_version,device_no,payload_sha256,upstream_envelope)
  values(p_user_id,p_session_id,p_bundle_id,p_environment,p_order_code,p_product_id,p_transaction_id,p_app_version,
    p_device_no,extensions.digest(p_payload,'sha256'),envelope)
  on conflict do nothing returning * into saved;
  inserted:=found;
  if not inserted then
    select * into saved from private.local_b_relay_orders
    where bundle_id=p_bundle_id and environment=p_environment and order_code=p_order_code for update;
    if not found or saved.user_id is distinct from p_user_id or saved.product_id is distinct from p_product_id
      or saved.transaction_id is distinct from p_transaction_id or saved.upstream_envelope is distinct from envelope then
      raise exception 'binding_conflict' using errcode='23505'; end if;
  end if;
  return jsonb_build_object('accepted',true,'registrationId',saved.id,'deliveryStatus',saved.status,'duplicate',not inserted);
end $$;

create function public.local_b_relay_claim(p_wake_token text)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare
  row private.local_b_relay_orders%rowtype;
  lease uuid;
  items jsonb:='[]'::jsonb;
  payload_bytes integer:=0;
  entry_bytes integer;
begin
  if p_wake_token is null or p_wake_token !~ '^[a-f0-9]{64}$' then raise exception 'invalid_dispatch' using errcode='42501'; end if;
  delete from private.local_b_relay_wakes where token_hash=extensions.digest(p_wake_token,'sha256') and expires_at>clock_timestamp();
  if not found then raise exception 'invalid_dispatch' using errcode='42501'; end if;
  for row in select * from private.local_b_relay_orders where status='pending' and next_attempt_at<=clock_timestamp()
    order by next_attempt_at,created_at,id for update skip locked limit 5 loop
    -- Bound the aggregate as well as each receipt; every claimed envelope must fit the Edge RPC reader.
    entry_bytes:=octet_length(row.upstream_envelope::text)+256;
    if payload_bytes+entry_bytes>3*1024*1024 then exit; end if;
    payload_bytes:=payload_bytes+entry_bytes;
    lease:=gen_random_uuid();
    update private.local_b_relay_orders set status='reserved',lease_id=lease,lease_until=clock_timestamp()+interval '2 minutes',
      claim_count=claim_count+1,updated_at=clock_timestamp() where id=row.id;
    insert into private.local_b_relay_attempts(registration_id,lease_id,status) values(row.id,lease,'reserved');
    items:=items||jsonb_build_array(jsonb_build_object('registrationId',row.id,'leaseId',lease,'upstream',row.upstream_envelope));
  end loop;
  return jsonb_build_object('items',items);
end $$;

create function public.local_b_relay_begin(p_registration_id uuid,p_lease_id uuid)
returns jsonb language plpgsql security invoker set search_path='' as $$
begin
  update private.local_b_relay_orders set status='sending',safe_retry_count=0,updated_at=clock_timestamp()
  where id=p_registration_id and lease_id=p_lease_id and status='reserved' and lease_until>clock_timestamp();
  if not found then return jsonb_build_object('send',false); end if;
  update private.local_b_relay_attempts set status='sending',started_at=clock_timestamp()
  where registration_id=p_registration_id and lease_id=p_lease_id and status='reserved';
  return jsonb_build_object('send',true);
end $$;

create function public.local_b_relay_complete(p_registration_id uuid,p_lease_id uuid,p_outcome text,p_http_status integer,p_business_code integer)
returns jsonb language plpgsql security invoker set search_path='' as $$
begin
  if p_outcome is null or p_outcome not in ('confirmed','rejected','unknown')
    or (p_outcome='confirmed' and (p_http_status is null or p_http_status not between 200 and 299 or p_business_code is distinct from 0))
    or (p_outcome='rejected' and (p_http_status is null or p_http_status not between 200 and 299 or p_business_code is null or p_business_code=0))
    or (p_http_status is not null and p_http_status not between 100 and 599) then
    raise exception 'invalid_request' using errcode='22023'; end if;
  update private.local_b_relay_orders set status=p_outcome,updated_at=clock_timestamp()
  where id=p_registration_id and lease_id=p_lease_id and status='sending';
  if not found then return jsonb_build_object('recorded',false); end if;
  update private.local_b_relay_attempts set status=p_outcome,completed_at=clock_timestamp(),http_status=p_http_status,
    business_code=p_business_code,reason='upstream_result'
  where registration_id=p_registration_id and lease_id=p_lease_id and status='sending';
  return jsonb_build_object('recorded',true);
end $$;

create function private.local_b_relay_reap()
returns void language plpgsql security invoker set search_path='' as $$
declare row private.local_b_relay_orders%rowtype;
begin
  for row in select * from private.local_b_relay_orders where status in ('reserved','sending') and lease_until<=clock_timestamp()
    order by lease_until for update skip locked limit 100 loop
    if row.status='reserved' then
      update private.local_b_relay_orders set status=case when safe_retry_count>=7 then 'retry_exhausted' else 'pending' end,
        safe_retry_count=safe_retry_count+1,next_attempt_at=clock_timestamp()+make_interval(secs=>least(60,2^least(6,safe_retry_count+1))::integer),
        updated_at=clock_timestamp() where id=row.id;
      update private.local_b_relay_attempts set status='not_started',completed_at=clock_timestamp(),reason='worker_not_started'
      where registration_id=row.id and lease_id=row.lease_id and status='reserved';
    else
      -- A committed send marker cannot prove whether upstream processed the request.
      update private.local_b_relay_orders set status='unknown',updated_at=clock_timestamp() where id=row.id;
      update private.local_b_relay_attempts set status='unknown',completed_at=clock_timestamp(),reason='worker_result_missing'
      where registration_id=row.id and lease_id=row.lease_id and status='sending';
    end if;
  end loop;
end $$;

create function private.local_b_relay_reconcile(p_registration_id uuid,p_expected_lease_id uuid,p_resolution text,p_evidence_reference text)
returns void language plpgsql security invoker set search_path='' as $$
declare row private.local_b_relay_orders%rowtype;
begin
  if p_resolution is null or p_resolution not in ('confirmed','rejected','not_delivered') or p_evidence_reference is null
    or length(btrim(p_evidence_reference)) not between 1 and 1000 then raise exception 'invalid_request' using errcode='22023'; end if;
  select * into row from private.local_b_relay_orders where id=p_registration_id for update;
  if not found or row.status not in ('unknown','rejected','retry_exhausted') or row.lease_id is distinct from p_expected_lease_id then
    raise exception 'binding_conflict' using errcode='23505'; end if;
  insert into private.local_b_relay_reconciliations(registration_id,lease_id,resolution,evidence_reference)
  values(row.id,row.lease_id,p_resolution,p_evidence_reference);
  update private.local_b_relay_orders set status=case when p_resolution='not_delivered' then 'pending' else p_resolution end,
    safe_retry_count=0,next_attempt_at=clock_timestamp(),updated_at=clock_timestamp() where id=row.id;
end $$;

create function private.local_b_relay_tick()
returns void language plpgsql security invoker set search_path='' set lock_timeout='750ms' as $$
declare token text;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('local-b-relay-tick',38404916)) then return; end if;
  perform private.local_b_relay_reap();
  delete from private.local_b_relay_wakes where expires_at<=clock_timestamp();
  if not exists(select 1 from private.local_b_relay_orders where status='pending' and next_attempt_at<=clock_timestamp()) then return; end if;
  token:=encode(extensions.gen_random_bytes(32),'hex');
  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(token,'sha256'),clock_timestamp()+interval '2 minutes');
  -- pg_net tables are unlogged and have existing PUBLIC grants: put ONLY a short-lived capability there.
  -- Frozen receipts, Auth credentials and service keys stay out of pg_net and logs.
  perform net.http_post(url:='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/local-entry-confirm/dispatch',
    headers:='{"Content-Type":"application/json"}'::jsonb,body:=jsonb_build_object('wakeToken',token),timeout_milliseconds:=55000);
end $$;

do $$ declare f record;begin
  for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private') and p.proname like 'local_b_relay_%' loop
    execute format('revoke all on function %s from public,anon,authenticated,service_role',f.signature);
    execute format('grant execute on function %s to service_role',f.signature);
  end loop;
end $$;
select cron.schedule('kiko-local-b-relay','* * * * *','select private.local_b_relay_tick()');

comment on table private.local_b_relay_orders is 'Durable frozen local-QA Socket purchase binding; accepted does not mean credited. No client grants.';
comment on function private.local_b_relay_reconcile(uuid,uuid,text,text) is 'Operator-only reconciliation with independent upstream evidence. not_delivered explicitly authorizes resending the original envelope; never infer it from a timeout.';
