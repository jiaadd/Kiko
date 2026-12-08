-- Regression source only; run later in a disposable DB with real migrations.
-- Caller supplies two existing fixture users/sessions, never production users.
-- Transaction rollback is mandatory. This task does not execute this file.
begin;
do $$
declare a uuid:=current_setting('test.owner')::uuid; b uuid:=current_setting('test.other')::uuid;
 s uuid:=current_setting('test.session')::uuid; bs uuid:=current_setting('test.other_session')::uuid;
 req uuid:=gen_random_uuid(); o jsonb; r jsonb; base integer; debt integer; tx jsonb;
begin
 o:=public.commerce_action(a,s,'begin_order',jsonb_build_object('request_id',req,'product_id','pbpzlrnnkragkmfg'));
 assert o=public.commerce_action(a,s,'begin_order',jsonb_build_object('request_id',req,'product_id','pbpzlrnnkragkmfg'));
 begin perform public.commerce_action(a,s,'begin_order',jsonb_build_object('request_id',req,'product_id','emqmswdiwbjbocjp'));raise exception 'expected conflict';exception when sqlstate 'P0001' then assert sqlerrm='order_conflict';end;
 select available into base from private.wallets where user_id=a;
 tx:=jsonb_build_object('transaction_id','999999999999','order_id',o->>'order_id','product_id','pbpzlrnnkragkmfg','environment','Production','state_time',1000,'revoked',false);
 r:=public.commerce_settle(a,s,tx,null);assert r->>'outcome'='credited';
 r:=public.commerce_settle(a,s,tx,null);assert r->>'outcome'='already_credited';
 assert (select available=base+100 from private.wallets where user_id=a);
 r:=public.commerce_settle(b,bs,tx,null);assert r->>'outcome'='credited_elsewhere';assert not r ? 'wallet';
 -- Distinct legitimately paid transactions may reuse the immutable order snapshot.
 perform public.commerce_settle(a,s,tx||'{"transaction_id":"999999999998"}',null);
 assert (select available=base+200 from private.wallets where user_id=a);
 -- Refund first never creates debt, reversal later grants once.
 perform public.commerce_settle(a,s,tx||'{"transaction_id":"999999999997","revoked":true}',null);
 assert (select refund_debt=0 from private.wallets where user_id=a);
 perform public.commerce_settle(a,s,tx||'{"transaction_id":"999999999997","revoked":false,"state_time":1500}',null);
 assert (select available=base+300 from private.wallets where user_id=a);
 -- Product snapshot binds even service-internal verified proof.
 begin perform public.commerce_settle(a,s,tx||'{"product_id":"emqmswdiwbjbocjp"}',null);raise exception 'expected mismatch';exception when sqlstate 'P0001' then assert sqlerrm='transaction_mismatch';end;
 -- Response loss / replay is the same idempotent call, no second grant.
 perform public.commerce_settle(a,s,tx,null);
 update private.wallets set available=0 where user_id=a; -- fixture models spent credit
 tx:=tx||'{"revoked":true,"state_time":2000}';
 perform public.commerce_settle(a,s,tx,'{"uuid":"22222222-2222-4222-8222-222222222222","type":"REFUND"}');
 assert (select refund_debt=100 from private.wallets where user_id=a);
 -- Late original charge must not undo refund; replay notification dedupes.
 perform public.commerce_settle(a,s,tx||'{"revoked":false,"state_time":1000}',null);
 assert (select refund_debt=100 from private.wallets where user_id=a);
 perform public.commerce_settle(a,s,tx||'{"revoked":false,"state_time":3000}','{"uuid":"33333333-3333-4333-8333-333333333333","type":"REFUND_REVERSED"}');
 assert (select refund_debt=0 and available=0 from private.wallets where user_id=a);
 -- Stale and duplicate notifications cannot undo a newer reversal.
 perform public.commerce_settle(a,s,tx,'{"uuid":"22222222-2222-4222-8222-222222222222","type":"REFUND"}');
 assert (select refund_debt=0 and available=0 from private.wallets where user_id=a);
 -- Future release/checkin/purchase inflows automatically absorb debt.
 update private.wallets set refund_debt=5 where user_id=a;
 update private.wallets set available=available+10 where user_id=a;
 assert (select refund_debt=0 and available=5 from private.wallets where user_id=a);
end $$;
rollback;
