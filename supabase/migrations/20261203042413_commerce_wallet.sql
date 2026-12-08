-- Append-only commerce migration. Existing wallet and ledger remain authoritative.
alter table private.wallets add column refund_debt integer not null default 0 check(refund_debt>=0);
alter table private.diamond_ledger drop constraint diamond_ledger_kind_check;
alter table private.diamond_ledger add constraint diamond_ledger_kind_check check(kind in ('checkin','reserve','commit','release','purchase','refund','refund_reversal'));
create table private.commerce_catalog(catalog_version text not null,product_id text primary key,diamonds integer not null check(diamonds>0),reference_usd numeric(8,2) not null);
insert into private.commerce_catalog values ('2026-12-02-v1','pbpzlrnnkragkmfg',100,0.99);
insert into private.commerce_catalog values ('2026-12-02-v1','emqmswdiwbjbocjp',220,1.99);
insert into private.commerce_catalog values ('2026-12-02-v1','ddpfjppcryvuodbh',600,4.99);
insert into private.commerce_catalog values ('2026-12-02-v1','krgmnrtzjuqnmbgl',1300,9.99);
insert into private.commerce_catalog values ('2026-12-02-v1','com.kiko.app.diamonds.1499',2100,14.99);
insert into private.commerce_catalog values ('2026-12-02-v1','phllaidngjzvqgtk',3000,19.99);
insert into private.commerce_catalog values ('2026-12-02-v1','gsofsesdhpprvomo',8000,49.99);
insert into private.commerce_catalog values ('2026-12-02-v1','pbfdatssjvzbjusw',18000,99.99);
create table private.commerce_orders(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles on delete cascade,request_id uuid not null,product_id text not null,diamonds integer not null check(diamonds>0),catalog_version text not null,created_at timestamptz not null default now(),unique(user_id,request_id));
create table private.commerce_transactions(transaction_id text primary key check(transaction_id ~ '^[0-9]{1,40}$'),order_id uuid not null references private.commerce_orders on delete cascade,environment text not null check(environment in ('Production','Sandbox')),revoked boolean not null,state_time bigint not null,updated_at timestamptz not null default now());
create table private.commerce_notifications(notification_uuid uuid primary key,notification_type text not null,transaction_id text,created_at timestamptz not null default now());
do $$ declare t text;begin
 foreach t in array array['commerce_catalog','commerce_orders','commerce_transactions','commerce_notifications'] loop
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;
end $$;
-- Runs before every legacy positive inflow too, so check-ins and releases repay debt.
create function private.commerce_absorb_debt() returns trigger language plpgsql set search_path='' as $$
declare paid integer;begin
 paid:=least(old.refund_debt,greatest(new.available-old.available,0));
 if paid>0 then new.available:=new.available-paid;new.refund_debt:=new.refund_debt-paid;end if;
 return new;
end $$;
create trigger commerce_absorb_debt before update on private.wallets for each row execute function private.commerce_absorb_debt();
create or replace function private.community_wallet(a uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('available',available,'reserved',reserved,'refund_debt',refund_debt,
 'server_time',now(),'next_reset_at',((now() at time zone 'UTC')::date+1)::timestamp at time zone 'UTC',
 'claimed_today',coalesce(last_checkin=(now() at time zone 'UTC')::date,false),
 'next_day',case when last_checkin in ((now() at time zone 'UTC')::date,(now() at time zone 'UTC')::date-1) and checkin_day<7 then checkin_day+1 else 1 end,
 'next_reward',(array[10,10,10,10,15,20,25])[case when last_checkin in ((now() at time zone 'UTC')::date,(now() at time zone 'UTC')::date-1) and checkin_day<7 then checkin_day+1 else 1 end]) from private.wallets where user_id=a;
$$;
create function public.commerce_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.commerce_orders;c private.commerce_catalog;items jsonb;tail jsonb;n integer;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 insert into private.wallets(user_id) values(p_user_id) on conflict do nothing;
 perform 1 from private.wallets where user_id=p_user_id for update;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_action='snapshot' then
 return jsonb_build_object('wallet',private.community_wallet(p_user_id),'catalog_version',(select min(catalog_version) from private.commerce_catalog),'products',(select jsonb_agg(jsonb_build_object('product_id',product_id,'diamonds',diamonds) order by diamonds) from private.commerce_catalog));
 elsif p_action='begin_order' then
 select * into o from private.commerce_orders where user_id=p_user_id and request_id=(p_payload->>'request_id')::uuid;
 if found then if o.product_id<>p_payload->>'product_id' then raise exception 'order_conflict';end if;
 else
 select * into c from private.commerce_catalog where product_id=p_payload->>'product_id';if not found then raise exception 'invalid_product';end if;
 insert into private.commerce_orders(user_id,request_id,product_id,diamonds,catalog_version) values(p_user_id,(p_payload->>'request_id')::uuid,c.product_id,c.diamonds,c.catalog_version) returning * into o;
 end if;
 return jsonb_build_object('order_id',o.id,'app_account_token',o.id,'product_id',o.product_id,'diamonds',o.diamonds,'catalog_version',o.catalog_version);
 elsif p_action='history' then
 n:=coalesce((p_payload->>'limit')::integer,20);if n not between 1 and 20 then raise exception 'invalid_input';end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.event_key desc),'[]') into items from
 (select event_key,kind,amount,created_at from private.diamond_ledger where user_id=p_user_id and
 (not(p_payload ? 'cursor') or (created_at,event_key)<((p_payload->'cursor'->>'timestamp')::timestamptz,p_payload->'cursor'->>'event_key')) order by created_at desc,event_key desc limit n+1) x;
 if jsonb_array_length(items)>n then items:=items-n;tail:=items->(n-1);end if;
 return jsonb_build_object('items',items)||case when tail is null then '{}'::jsonb else jsonb_build_object('next_cursor',jsonb_build_object('timestamp',tail->>'created_at','event_key',tail->>'event_key')) end;
 else raise exception 'invalid_action';end if;
end $$;
-- Only the verifier passes this internal proof; never exposed through a public action.
create function public.commerce_settle(p_user_id uuid,p_session_id uuid,p_tx jsonb,p_notification jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare o private.commerce_orders;t private.commerce_transactions;w private.wallets;was boolean;rev boolean:=(p_tx->>'revoked')::boolean;changed boolean:=false;outcome text;delta integer;stamp bigint:=(p_tx->>'state_time')::bigint;begin
 if p_notification is null and not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 -- Same transaction serializes before wallet; legacy code never takes commerce locks.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('commerce:'||(p_tx->>'transaction_id'),4091));
 select * into o from private.commerce_orders where id=(p_tx->>'order_id')::uuid;
 if not found then raise exception 'order_unavailable';end if;
 if o.product_id<>p_tx->>'product_id' then raise exception 'transaction_mismatch';end if;
 if not private.social_available(o.user_id) then raise exception 'order_unavailable';end if;
 insert into private.wallets(user_id) values(o.user_id) on conflict do nothing;
 select * into w from private.wallets where user_id=o.user_id for update;
 if p_notification is null and not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 select * into t from private.commerce_transactions where transaction_id=p_tx->>'transaction_id';
 was:=found;
 if was and (t.order_id<>o.id or t.environment<>p_tx->>'environment') then raise exception 'transaction_mismatch';end if;
 if not was then
 insert into private.commerce_transactions values(p_tx->>'transaction_id',o.id,p_tx->>'environment',rev,stamp,now());
 if not rev then delta:=o.diamonds;changed:=true;end if;
 elsif stamp>t.state_time then
 update private.commerce_transactions set revoked=rev,state_time=stamp,updated_at=now() where transaction_id=t.transaction_id;
 if t.revoked<>rev then delta:=case when rev then -o.diamonds else o.diamonds end;changed:=true;end if;
 else rev:=t.revoked;end if;
 if p_notification is not null then
 insert into private.commerce_notifications(notification_uuid,notification_type,transaction_id) values((p_notification->>'uuid')::uuid,p_notification->>'type',p_tx->>'transaction_id') on conflict do nothing;
 end if;
 if changed then
 if delta>0 then update private.wallets set available=available+delta where user_id=o.user_id;
 else update private.wallets set available=greatest(available+delta,0),refund_debt=refund_debt+greatest(-delta-available,0) where user_id=o.user_id;end if;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(o.user_id,'apple:'||(p_tx->>'transaction_id')||':'||stamp::text,
 case when delta<0 then 'refund' when was then 'refund_reversal' else 'purchase' end,abs(delta));
 end if;
 outcome:=case when rev then 'revoked' when changed then 'credited' else 'already_credited' end;
 if p_user_id is distinct from o.user_id then return jsonb_build_object('transaction_id',p_tx->>'transaction_id','finish_transaction',true,'outcome',case when rev then 'revoked' else 'credited_elsewhere' end);end if;
 return jsonb_build_object('transaction_id',p_tx->>'transaction_id','finish_transaction',true,'outcome',outcome,'wallet',private.community_wallet(o.user_id));
end $$;
revoke all on function public.commerce_action(uuid,uuid,text,jsonb),public.commerce_settle(uuid,uuid,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.commerce_action(uuid,uuid,text,jsonb),public.commerce_settle(uuid,uuid,jsonb,jsonb) to service_role;
revoke all on function private.commerce_absorb_debt() from public,anon,authenticated;
