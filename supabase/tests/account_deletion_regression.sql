-- UNEXECUTED SOURCE. Isolated pre-existing harness only, no fixtures/providers.
-- Harness sets kiko.regression.{owner_a,session_a,owner_b,session_b,request_a,
-- conversation,own_message,peer_message,foreign_request,audit_operation,
-- retained_report,erased_order,erased_product,late_object,lease_a}.
-- All following mutations roll back. Never run on production.
begin;
do $$
declare a uuid:=current_setting('kiko.regression.owner_a')::uuid;s uuid:=current_setting('kiko.regression.session_a')::uuid;
 b uuid:=current_setting('kiko.regression.owner_b')::uuid;sb uuid:=current_setting('kiko.regression.session_b')::uuid;r uuid:=current_setting('kiko.regression.request_a')::uuid;
 j jsonb;again jsonb;rejected boolean:=false;
begin
 -- testOwnAndOtherRequestScope
 j:=public.account_deletion_action(a,s,'request',jsonb_build_object('request_id',r,'confirmation','DELETE'));
 again:=public.account_deletion_action(a,s,'request',jsonb_build_object('request_id',gen_random_uuid(),'confirmation','DELETE'));
 if j<>again or j->>'status'<>'accepted' then raise exception 'canonical receipt mismatch';end if;
 if public.account_deletion_action(b,sb,'status','{}')->>'status'<>'none' then raise exception 'foreign status leaked';end if;
 begin perform public.account_deletion_action(b,sb,'request',jsonb_build_object('request_id',r,'confirmation','DELETE'));exception when others then if sqlerrm<>'operation_conflict' then raise;end if;rejected:=true;end;
 if not rejected or private.social_live(a,s) then raise exception 'request scope/access fence failed';end if;
 if exists(select 1 from pg_policies where tablename='profiles' and policyname='profiles_update_own' and (qual not like '%social_event_session%' or with_check not like '%social_event_session%')) then raise exception 'direct profile update fence missing';end if;
end $$;
rollback;

-- testOwnMessagesErasePeerMessagesRemain: harness provides a leased accepted job,
-- zero matching Storage metadata and a live peer; own sender content must cascade.
begin;
do $$
declare a uuid:=current_setting('kiko.regression.owner_a')::uuid;b uuid:=current_setting('kiko.regression.owner_b')::uuid;sb uuid:=current_setting('kiko.regression.session_b')::uuid;
 r uuid:=current_setting('kiko.regression.request_a')::uuid;l uuid:=current_setting('kiko.regression.lease_a')::uuid;c uuid:=current_setting('kiko.regression.conversation')::uuid;p jsonb;page2 jsonb;rejected boolean:=false;
begin
 p:=public.account_deletion_step(r,l,'purge','{}');if p->>'phase'<>'purged' then raise exception 'purge did not complete';end if;
 if exists(select 1 from public.social_messages where sender_id=a) or not exists(select 1 from public.social_messages where id=current_setting('kiko.regression.peer_message')::uuid and sender_id=b) then raise exception 'message ownership cascade failed';end if;
 p:=public.social_action(b,sb,'messages',jsonb_build_object('conversation_id',c,'limit',1));
 if p->'conversation'->>'read_only'<>'true' or p->'conversation'->'peer'<>'null'::jsonb or p->'conversation'->>'unread_count'<>'0' or exists(select 1 from jsonb_array_elements(p->'items') x where x->>'sender_id'<>b::text or x->>'read_by_peer'<>'false') then raise exception 'readonly privacy projection failed';end if;
 if p->'next_cursor'<>'null'::jsonb then page2:=public.social_action(b,sb,'messages',jsonb_build_object('conversation_id',c,'limit',1,'cursor',p->'next_cursor'));if page2->'items' @> jsonb_build_array(p->'items'->0) then raise exception 'pagination duplicate';end if;end if;
 begin perform public.social_action(b,sb,'send_message',jsonb_build_object('conversation_id',c,'id',gen_random_uuid(),'body','must reject'));exception when others then if sqlerrm<>'unavailable' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'readonly mutation accepted';end if;
end $$;
rollback;

-- testAuditErasureKeepsReporterProjectionAndRejectsOldOperation
begin;
do $$
declare r uuid:=current_setting('kiko.regression.request_a')::uuid;l uuid:=current_setting('kiko.regression.lease_a')::uuid;op uuid:=current_setting('kiko.regression.audit_operation')::uuid;rejected boolean:=false;p jsonb;
begin
 perform public.account_deletion_step(r,l,'purge','{}');
 if exists(select 1 from private.support_review_audit where operation_id=op) then raise exception 'private audit retained';end if;
 p:=public.support_action(current_setting('kiko.regression.owner_b')::uuid,current_setting('kiko.regression.session_b')::uuid,'report',jsonb_build_object('id',current_setting('kiko.regression.retained_report'),'source','social'));
 if p->'report'->>'target_type' is null or p->'report' ?| array['private_note','payload','operator_id','author_id'] then raise exception 'report projection changed';end if;
 begin perform public.support_review_report(op,'social',gen_random_uuid(),'pending','resolved','none','isolated','',null);exception when others then if sqlerrm<>'operation_expired' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'erased operation reusable';end if;
end $$;
rollback;

-- testErasedOrderNoNewWalletCredit: proof payload is supplied by isolated trusted
-- verifier harness only; this file does not call Apple or expose a client route.
begin;
do $$
declare before_wallet jsonb;p jsonb;b uuid:=current_setting('kiko.regression.owner_b')::uuid;sb uuid:=current_setting('kiko.regression.session_b')::uuid;
begin
 perform public.account_deletion_step(current_setting('kiko.regression.request_a')::uuid,current_setting('kiko.regression.lease_a')::uuid,'purge','{}');
 before_wallet:=private.community_wallet(b);
 p:=public.commerce_settle(b,sb,jsonb_build_object('transaction_id','123456789','order_id',current_setting('kiko.regression.erased_order'),'product_id',current_setting('kiko.regression.erased_product'),'environment','Sandbox','state_time',1,'revoked',false));
 if p->>'outcome'<>'account_deleted' or p->>'finish_transaction'<>'true' or p ? 'wallet' or private.community_wallet(b)<>before_wallet then raise exception 'erased purchase credited';end if;
end $$;
rollback;

-- testBusyPurgeRollsBackAndRetainsJob — external deterministic two-session steps.
-- A: BEGIN; hold EACH pre-existing profile/video/wallet/audit row lock in separate
-- schedules; B executes block below while A remains open. No sleeps or fixtures.
-- A lock statements: SELECT 1 FROM public.profiles WHERE id=:owner_a FOR UPDATE;
-- SELECT 1 FROM public.short_videos WHERE user_id=:owner_a FOR UPDATE;
-- SELECT 1 FROM private.wallets WHERE user_id=:owner_a FOR UPDATE;
-- SELECT 1 FROM private.support_review_audit WHERE operation_id=:audit_operation FOR UPDATE;
-- Harness observes B lock wait, awaits bounded timeout result, rolls A/B back.
begin;
do $$
declare p jsonb;a uuid:=current_setting('kiko.regression.owner_a')::uuid;r uuid:=current_setting('kiko.regression.request_a')::uuid;
begin
 p:=public.account_deletion_step(r,current_setting('kiko.regression.lease_a')::uuid,'purge','{}');
 if p->>'retry'<>'true' or not exists(select 1 from auth.users where id=a) or not exists(select 1 from private.account_deletion_jobs where request_id=r and phase='requested') or not exists(select 1 from private.support_review_audit where operation_id=current_setting('kiko.regression.audit_operation')::uuid) then raise exception 'busy purge partially erased/lost job';end if;
end $$;
rollback;

-- testLateMediaRetirementAfterInitialJobScrubAndCursorWrap: isolated harness
-- preloads a physically existing late object through authorized Storage API only,
-- a scrubbed finished job and corresponding private retired HMAC; no SQL object DML.
begin;
do $$
declare ident uuid:=current_setting('kiko.regression.late_object')::uuid;
begin
 update private.account_deletion_config set scan_cursor='ffffffff-ffff-ffff-ffff-ffffffffffff';
 perform private.account_deletion_sweep();perform private.account_deletion_sweep();
 if not exists(select 1 from private.account_deletion_media where object_id=ident) then raise exception 'late object behind cursor forgotten';end if;
 if exists(select 1 from private.account_deletion_jobs where request_id=current_setting('kiko.regression.request_a')::uuid and user_id is not null) then raise exception 'finished job owner not scrubbed';end if;
end $$;
rollback;

-- Additional actual RPC isolation/blocked-present coverage for retained history.
-- Harness supplies foreign live owner_c/session_c and blocked_conversation with
-- BOTH real participants still present (block or ban). No fixture creation here.
begin;
do $$
declare p jsonb;rejected boolean:=false;c uuid:=current_setting('kiko.regression.conversation')::uuid;
 b uuid:=current_setting('kiko.regression.owner_b')::uuid;sb uuid:=current_setting('kiko.regression.session_b')::uuid;
begin
 begin perform public.social_action(current_setting('kiko.regression.owner_c')::uuid,current_setting('kiko.regression.session_c')::uuid,'messages',jsonb_build_object('conversation_id',c));exception when others then if sqlerrm<>'unavailable' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'foreign history exposed';end if;
 rejected:=false;
 begin perform public.social_action(b,sb,'messages',jsonb_build_object('conversation_id',current_setting('kiko.regression.blocked_conversation')::uuid));exception when others then if sqlerrm<>'unavailable' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'blocked present peer reopened';end if;
end $$;
rollback;

-- Claim replay and lease fence SOURCE ONLY. Harness supplies an already issued
-- wake token for isolated existing due work; never issue or print a token here.
begin;
do $$
declare p jsonb;rejected boolean:=false;
begin
 p:=public.account_deletion_claim(current_setting('kiko.regression.wake_token'));
 if p->>'kind'='empty' then raise exception 'harness has no due work';end if;
 begin perform public.account_deletion_claim(current_setting('kiko.regression.wake_token'));exception when others then if sqlerrm<>'invalid_wake' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'wake replay accepted';end if;
 rejected:=false;
 begin perform public.account_deletion_step((p->>'request_id')::uuid,gen_random_uuid(),case when p->>'kind'='media' then 'media_manifest' else 'manifest' end,'{}');exception when others then if sqlerrm<>'invalid_lease' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'lease forgery accepted';end if;
end $$;
rollback;

-- Recheck can never authorize a metadata mutation or finish on Storage response.
-- With a pre-existing matching object (created out of band through Storage API),
-- both purge and finish must retain Auth/job; no SQL Storage mutation is used.
begin;
do $$
declare r uuid:=current_setting('kiko.regression.request_with_object')::uuid;l uuid:=current_setting('kiko.regression.lease_with_object')::uuid;a uuid:=current_setting('kiko.regression.owner_with_object')::uuid;p jsonb;
begin
 p:=public.account_deletion_step(r,l,'purge','{}');
 if p->>'retry'<>'true' or not exists(select 1 from auth.users where id=a) or not exists(select 1 from private.account_deletion_jobs where request_id=r and phase='requested') then raise exception 'authoritative storage recheck bypassed';end if;
end $$;
rollback;
