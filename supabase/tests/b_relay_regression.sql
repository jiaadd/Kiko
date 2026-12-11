-- All synthetic relay rows, wake tokens and queued HTTP requests roll back before dispatch.
begin;
do $$
declare
  u uuid; s uuid; a uuid; a_session uuid;
  first_result jsonb; result jsonb; delivery uuid; lease uuid;
  wake text := encode(extensions.gen_random_bytes(32),'hex');
  different_wake text;
  order_ref text := 'rollback-relay-' || gen_random_uuid()::text;
  transaction_ref text := (9000000000000000000 + trunc(random()*999999999))::bigint::text;
  record_count integer;
  roles text;
begin
  select x.id,y.id into u,s from auth.users x join auth.sessions y on y.user_id=x.id
  where private.social_live(x.id,y.id) and not exists(select 1 from kiko_qa.entry_overrides o where o.user_id=x.id and o.variant='a')
  order by y.created_at desc limit 1;
  select x.id,y.id into a,a_session from auth.users x join auth.sessions y on y.user_id=x.id
  join kiko_qa.entry_overrides o on o.user_id=x.id and o.variant='a'
  where private.social_live(x.id,y.id) order by y.created_at desc limit 1;
  if u is null or a is null then raise exception 'Real live A and B sessions are required'; end if;

  execute 'set local role service_role';
  first_result := public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
  if first_result->>'accepted'<>'true' or first_result->>'duplicate'<>'false' or first_result->>'deliveryStatus'<>'pending' then
    raise exception 'Initial acceptance failed'; end if;
  delivery := (first_result->>'registrationId')::uuid;
  result := public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
  if result->>'duplicate'<>'true' or (result->>'registrationId')::uuid<>delivery then raise exception 'Repeat did not reuse binding'; end if;
  select count(*) into record_count from private.local_b_relay_orders where id=delivery;
  if record_count<>1 then raise exception 'Duplicate ledger rows'; end if;

  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.two',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'SKU reassignment must fail'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref||'-other','sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'Transaction reassignment must fail'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref||'1','cmVjZWlwdC1h','Sandbox');
    raise exception 'Order reassignment must fail'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1i','Sandbox');
    raise exception 'Frozen receipt replacement must fail'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.1','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'Frozen version replacement must fail'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(u,'00000000-0000-4000-8000-000000000000','im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'Revoked session must fail'; exception when invalid_authorization_specification then null; end;
  begin
    perform public.local_b_relay_accept(a,a_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'A must not call B relay'; exception when insufficient_privilege then null; end;

  -- A distinct stored owner cannot be stolen by the currently authenticated account.
  begin update private.local_b_relay_orders set user_id=gen_random_uuid() where id=delivery;
    raise exception 'Runtime role may reassign owner';exception when insufficient_privilege then null;end;
  execute 'reset role';
  update private.local_b_relay_orders set user_id=gen_random_uuid() where id=delivery;
  execute 'set local role service_role';
  begin
    perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
    raise exception 'Original owner reassignment must fail'; exception when unique_violation then null; end;
  execute 'reset role';
  update private.local_b_relay_orders set user_id=u where id=delivery;
  execute 'set local role service_role';

  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(wake,'sha256'),clock_timestamp()+interval '2 minutes');
  result:=public.local_b_relay_claim(wake);
  if jsonb_array_length(result->'items')<>1 or (result#>>'{items,0,registrationId}')::uuid<>delivery then raise exception 'Claim failed'; end if;
  if result#>'{items,0,upstream}' <> jsonb_build_object('lg3m7f8d','1.0','g51usk3ix9','30000000-0000-4000-8000-000000000001',
    'fnpwczue',transaction_ref,'jopqqh4z','cmVjZWlwdC1h','z3xe7ik0y0',order_ref) then raise exception 'Frozen fields changed'; end if;
  lease:=(result#>>'{items,0,leaseId}')::uuid;
  begin perform public.local_b_relay_claim(wake); raise exception 'Capability must be one-time'; exception when insufficient_privilege then null; end;
  if public.local_b_relay_begin(delivery,gen_random_uuid())->>'send'<>'false' then raise exception 'Wrong lease may send'; end if;
  if public.local_b_relay_begin(delivery,lease)->>'send'<>'true' then raise exception 'Lease did not start'; end if;
  if public.local_b_relay_begin(delivery,lease)->>'send'<>'false' then raise exception 'Duplicate begin may send'; end if;
  perform public.local_b_relay_complete(delivery,lease,'unknown',null,null);
  result:=public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
  if result->>'duplicate'<>'true' or result->>'deliveryStatus'<>'unknown' then raise exception 'Unknown delivery must still be accepted as duplicate'; end if;

  different_wake:=encode(extensions.gen_random_bytes(32),'hex');
  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(different_wake,'sha256'),clock_timestamp()+interval '2 minutes');
  result:=public.local_b_relay_claim(different_wake);
  if jsonb_array_length(result->'items')<>0 then raise exception 'Unknown requests must never auto-resend'; end if;
  begin
    perform private.local_b_relay_reconcile(delivery,lease,'not_delivered','');raise exception 'Reconciliation requires evidence';
    exception when invalid_parameter_value then null; end;
  perform private.local_b_relay_reconcile(delivery,lease,'not_delivered','Synthetic rollback-only evidence, no request was sent');
  if not exists(select 1 from private.local_b_relay_orders where id=delivery and status='pending') then raise exception 'Verified not-delivered must resume'; end if;

  -- A reserved-but-not-started lease may safely retry; a started lease cannot.
  update private.local_b_relay_orders set status='reserved',lease_until=clock_timestamp()-interval '1 second' where id=delivery;
  perform private.local_b_relay_reap();
  if not exists(select 1 from private.local_b_relay_orders where id=delivery and status='pending' and next_attempt_at>clock_timestamp()) then raise exception 'Not-started retry missing'; end if;
  update private.local_b_relay_orders set status='sending',lease_until=clock_timestamp()-interval '1 second' where id=delivery;
  perform private.local_b_relay_reap();
  if not exists(select 1 from private.local_b_relay_orders where id=delivery and status='unknown') then raise exception 'Stale sending must require reconciliation'; end if;
  if public.local_b_relay_complete(delivery,lease,'confirmed',200,0)->>'recorded'<>'false' then raise exception 'Late completion must not overwrite reconciliation'; end if;

  foreach roles in array array['anon','authenticated'] loop
    execute 'reset role';execute format('set local role %I',roles);
    begin perform 1 from private.local_b_relay_orders;raise exception 'Client may read receipts'; exception when insufficient_privilege then null; end;
    begin perform public.local_b_relay_claim(wake);raise exception 'Client may claim deliveries'; exception when insufficient_privilege then null; end;
    begin perform public.local_b_relay_accept(u,s,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',order_ref,'sku.one',transaction_ref,'cmVjZWlwdC1h','Sandbox');
      raise exception 'Client may invoke privileged RPC';exception when insufficient_privilege then null;end;
  end loop;
  execute 'reset role';
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private') and p.proname like 'local_b_relay_%' and p.prosecdef) then raise exception 'New relay functions must be SECURITY INVOKER'; end if;
  if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='private' and c.relname like 'local_b_relay_%' and c.relkind='r' and not c.relrowsecurity) then raise exception 'Missing private RLS'; end if;
end $$;
-- P01/P02/P03: persisted recovery after a discarded acceptance response, then confirmed recovery.
-- The distinct B owner uses an existing live session. No Auth users or sessions are written.
do $$
declare
  owner_id uuid; owner_session uuid; other_id uuid; other_session uuid;
  order_ref text:='recovery-rollback-'||gen_random_uuid();
  transaction_ref text:=(7000000000000000000+trunc(random()*999999999))::bigint::text;
  result jsonb; saved_id uuid; lease uuid;
  wake text; i integer;
begin
  select u.id,s.id into owner_id,owner_session from auth.users u join auth.sessions s on s.user_id=u.id
  where private.social_live(u.id,s.id) and not exists(select 1 from kiko_qa.entry_overrides o where o.user_id=u.id and o.variant='a')
  order by s.created_at desc limit 1;
  select u.id,s.id into other_id,other_session from auth.users u join auth.sessions s on s.user_id=u.id
  where u.id<>owner_id and private.social_live(u.id,s.id)
    and not exists(select 1 from kiko_qa.entry_overrides o where o.user_id=u.id and o.variant='a')
  order by s.created_at desc limit 1;
  if owner_id is null or other_id is null then raise exception 'Two distinct real live B owners are required'; end if;
  execute 'set local role service_role';

  -- Discard the response as a client would after losing the acceptance connection.
  perform public.local_b_relay_accept(owner_id,owner_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
    order_ref,'sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
  select id into saved_id from private.local_b_relay_orders where order_code=order_ref;
  if saved_id is null then raise exception 'Discarded acceptance did not persist a registration'; end if;
  for i in 1..5 loop
    result:=public.local_b_relay_accept(owner_id,owner_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
      order_ref,'sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
    if result->>'duplicate' is distinct from 'true' or (result->>'registrationId')::uuid is distinct from saved_id
      or result->>'deliveryStatus' is distinct from 'pending' then
      raise exception 'Lost-response recovery must reuse the persisted registration'; end if;
  end loop;

  begin
    perform public.local_b_relay_accept(other_id,other_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
      order_ref,'sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
    raise exception 'A different B account stole the original binding'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(other_id,other_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
      order_ref||'-other','sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
    raise exception 'A different B account reused the original Apple transaction'; exception when unique_violation then null; end;
  begin
    perform public.local_b_relay_accept(other_id,owner_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
      order_ref,'sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
    raise exception 'A different B account borrowed the original session'; exception when invalid_authorization_specification then null; end;
  if (select count(*) from private.local_b_relay_orders where bundle_id='im.seex.sao2' and environment='Sandbox'
      and (order_code=order_ref or transaction_id=transaction_ref))<>1
    or not exists(select 1 from private.local_b_relay_orders where id=saved_id and user_id=owner_id and accepted_session_id=owner_session) then
    raise exception 'Account switching changed the original owner or created a second registration'; end if;

  wake:=encode(extensions.gen_random_bytes(32),'hex');
  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(wake,'sha256'),clock_timestamp()+interval '2 minutes');
  result:=public.local_b_relay_claim(wake);
  if jsonb_array_length(result->'items') is distinct from 1 or (result#>>'{items,0,registrationId}')::uuid is distinct from saved_id then
    raise exception 'Recovery did not retain its original pending delivery'; end if;
  lease:=(result#>>'{items,0,leaseId}')::uuid;
  if public.local_b_relay_begin(saved_id,lease)->>'send' is distinct from 'true' then raise exception 'Recovered delivery did not start'; end if;
  if public.local_b_relay_begin(saved_id,lease)->>'send' is distinct from 'false' then raise exception 'A repeated recovered lease may send twice'; end if;
  if public.local_b_relay_complete(saved_id,lease,'confirmed',200,0)->>'recorded' is distinct from 'true' then
    raise exception 'Successful delivery was not recorded'; end if;

  for i in 1..5 loop
    result:=public.local_b_relay_accept(owner_id,owner_session,'im.seex.sao2','1.0','30000000-0000-4000-8000-000000000001',
      order_ref,'sku.recovery',transaction_ref,'cmVjZWlwdC1yZWNvdmVyeQ==','Sandbox');
    if result->>'duplicate' is distinct from 'true' or (result->>'registrationId')::uuid is distinct from saved_id
      or result->>'deliveryStatus' is distinct from 'confirmed' then
      raise exception 'Confirmed recovery must retain its original registration and outcome'; end if;
  end loop;
  if public.local_b_relay_complete(saved_id,lease,'unknown',null,null)->>'recorded' is distinct from 'false' then
    raise exception 'Duplicate completion may replace a final result'; end if;
  wake:=encode(extensions.gen_random_bytes(32),'hex');
  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(wake,'sha256'),clock_timestamp()+interval '2 minutes');
  result:=public.local_b_relay_claim(wake);
  if jsonb_array_length(result->'items') is distinct from 0 or (select count(*) from private.local_b_relay_attempts where registration_id=saved_id)<>1 then
    raise exception 'Confirmed recovery scheduled a second delivery attempt'; end if;
  execute 'reset role';
  if exists(select 1 from pg_constraint where contype='f' and conrelid='private.local_b_relay_orders'::regclass
    and confrelid='auth.users'::regclass) then raise exception 'Auth deletion may remove an ownership tombstone'; end if;
end $$;
-- A claimed batch must fit the edge RPC response limit even when several receipts are large.
do $$
declare
  receipt text:=repeat('a',1048576);
  wake text:=encode(extensions.gen_random_bytes(32),'hex');
  result jsonb;
  i integer;
  order_ref text;
begin
  for i in 1..5 loop
    order_ref:='large-rollback-'||i||'-'||gen_random_uuid();
    insert into private.local_b_relay_orders(user_id,accepted_session_id,bundle_id,environment,order_code,product_id,
      transaction_id,app_version,device_no,payload_sha256,upstream_envelope,next_attempt_at)
    values(gen_random_uuid(),gen_random_uuid(),'im.seex.sao2','Sandbox',order_ref,'sku.one',
      '8'||i||'00000000000000001','1.0','30000000-0000-4000-8000-000000000001',extensions.digest(receipt,'sha256'),
      jsonb_build_object('lg3m7f8d','1.0','g51usk3ix9','30000000-0000-4000-8000-000000000001','fnpwczue','8'||i||'00000000000000001',
        'jopqqh4z',receipt,'z3xe7ik0y0',order_ref),clock_timestamp()-interval '1 day');
  end loop;
  insert into private.local_b_relay_wakes(token_hash,expires_at) values(extensions.digest(wake,'sha256'),clock_timestamp()+interval '2 minutes');
  execute 'set local role service_role';
  result:=public.local_b_relay_claim(wake);
  if jsonb_array_length(result->'items')<1 or octet_length(result::text)>=4*1024*1024 then
    raise exception 'Claim batch exceeds the edge response byte limit'; end if;
  execute 'reset role';
end $$;
rollback;
select jsonb_build_object('b_relay_regression','passed','mutations','rolled_back','upstream_requests',0) as result;
