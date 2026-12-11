-- Transactional regression: synthetic receipts and queued wakes never commit.
-- pg_net starts HTTP only after commit, so this sends no synthetic payment.
begin;
set local statement_timeout = '10s';
create temporary table immediate_dispatch_results(bundle_id text,passed boolean,detail text) on commit drop;
do $$
declare
  owner_id uuid; owner_session uuid; bundle text;
  order_ref text; transaction_ref text; result jsonb; registration uuid;
  queued integer; wake_body jsonb; queued_headers jsonb; queued_method text;
begin
  select u.id,s.id into owner_id,owner_session from auth.users u join auth.sessions s on s.user_id=u.id
  where private.social_live(u.id,s.id)
    and not exists(select 1 from kiko_qa.entry_overrides o where o.user_id=u.id and o.variant='a')
  order by s.created_at desc limit 1;
  if owner_id is null then raise exception 'A real live B session is required'; end if;
  foreach bundle in array array['im.seex.sao2','com.kiko.travelcommunity'] loop
    begin
      order_ref:='immediate-rollback-'||gen_random_uuid();
      transaction_ref:=(6000000000000000000+trunc(random()*999999999))::bigint::text;
      execute 'set local role service_role';
      result:=public.local_b_relay_accept(owner_id,owner_session,bundle,'1.0',
        '30000000-0000-4000-8000-000000000001',order_ref,'sku.immediate',transaction_ref,'cmVjZWlwdC1h','Sandbox');
      registration:=(result->>'registrationId')::uuid;
      if result->>'accepted' is distinct from 'true' or result->>'duplicate' is distinct from 'false' then
        raise exception 'Initial durable acceptance failed'; end if;
      -- The new order and its wake must be written by this same transaction.
      select count(*) into queued from net.http_request_queue q
      where q.xmin=(select xmin from private.local_b_relay_orders where id=registration)
        and q.url='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/local-entry-confirm/dispatch';
      if queued<>1 then raise exception 'Immediate dispatch missing: expected one queued wake, got %',queued; end if;
      select convert_from(q.body,'UTF8')::jsonb,q.headers,q.method into wake_body,queued_headers,queued_method
      from net.http_request_queue q
      where q.xmin=(select xmin from private.local_b_relay_orders where id=registration)
        and q.url='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/local-entry-confirm/dispatch';
      if queued_method<>'POST' or queued_headers<>'{"Content-Type":"application/json"}'::jsonb
        or wake_body-'wakeToken'<>'{}'::jsonb or jsonb_typeof(wake_body->'wakeToken') is distinct from 'string'
        or (wake_body->>'wakeToken') !~ '^[a-f0-9]{64}$' then
        raise exception 'The wake must contain only the existing one-time capability'; end if;
      if not exists(select 1 from private.local_b_relay_wakes
        where token_hash=extensions.digest(wake_body->>'wakeToken','sha256')
          and expires_at>clock_timestamp()+interval '1 minute'
          and expires_at<=clock_timestamp()+interval '2 minutes') then
        raise exception 'Missing short-lived hashed capability'; end if;
      result:=public.local_b_relay_accept(owner_id,owner_session,bundle,'1.0',
        '30000000-0000-4000-8000-000000000001',order_ref,'sku.immediate',transaction_ref,'cmVjZWlwdC1h','Sandbox');
      if result->>'duplicate' is distinct from 'true' or (result->>'registrationId')::uuid<>registration then
        raise exception 'Duplicate acceptance changed the binding'; end if;
      begin
        perform public.local_b_relay_accept(owner_id,owner_session,bundle,'1.0',
          '30000000-0000-4000-8000-000000000001',order_ref,'sku.other',transaction_ref,'cmVjZWlwdC1h','Sandbox');
        raise exception 'A conflicting binding must fail';
      exception when unique_violation then null; end;
      select count(*) into queued from net.http_request_queue q
      where q.xmin=(select xmin from private.local_b_relay_orders where id=registration)
        and q.url='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/local-entry-confirm/dispatch';
      if queued<>1 then raise exception 'Duplicate or conflicting acceptance scheduled an extra wake'; end if;
      execute 'reset role';
      insert into immediate_dispatch_results values(bundle,true,'Immediate single wake, capability isolation, duplicate/conflict checks passed');
    exception when others then
      execute 'reset role';
      insert into immediate_dispatch_results values(bundle,false,sqlerrm);
    end;
  end loop;
end $$;
select * from immediate_dispatch_results order by bundle_id;
rollback;
