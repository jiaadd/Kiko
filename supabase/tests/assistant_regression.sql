-- UNEXECUTED regression harness. Requires pre-existing dedicated disposable users,
-- live sessions, funded wallet and conversations supplied by an authorized runner.
-- No fixture users/credits are created by this file. Run only under separate approval.
-- psql variables: owner, session, conversation (owned), other_conversation
-- (other owner), request, expiry_request, revoked_request, invalidated_request.
-- All request UUIDs must be fresh; wallet needs at least 5 available per step.
begin;
create function pg_temp.ai_assert(ok boolean) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'assistant assertion failed';end if;end$$;
select public.assistant_action(:'owner',:'session','accept_consent','{"version":"siliconflow-v1","recipient":"SiliconFlow"}',false);
select public.assistant_action(:'owner',:'session','submit',jsonb_build_object('conversation_id',:'conversation','request_id',:'request','question','Paris?'),true,clock_timestamp()+interval '1 hour') as reserved \gset
-- Same UUID after lost response returns state without new work/reservation.
select public.assistant_action(:'owner',:'session','submit',jsonb_build_object('conversation_id',:'conversation','request_id',:'request','question','Paris?'),false) as retry \gset
select pg_temp.ai_assert(not (:'retry'::jsonb ? '_work'));
select pg_temp.ai_assert((select count(*)=1 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'request'||':reserve' and kind='ai_reserve' and amount=5));
-- Owner/request payload conflict and cross-owner conversation have no disclosure.
create function pg_temp.expect_ai_error(u uuid,s uuid,c uuid,r uuid,q text,expected text,ready boolean default true) returns void language plpgsql as $$begin
 begin perform public.assistant_action(u,s,'submit',jsonb_build_object('conversation_id',c,'request_id',r,'question',q),ready,clock_timestamp()+interval '1 hour');raise exception 'missing expected rejection';
 exception when others then if sqlerrm<>expected then raise;end if;end;
end$$;
select pg_temp.expect_ai_error(:'owner',:'session',:'conversation',:'request','Changed?','request_conflict');
select pg_temp.expect_ai_error(:'owner',:'session',:'other_conversation',:'request','Paris?','request_conflict');
select pg_temp.expect_ai_error(:'owner',:'session',:'other_conversation',gen_random_uuid(),'Paris?','not_found');
-- Fenced completion, then same completion/status/retry must yield one commit.
select public.assistant_finish(:'owner',:'request',(:'reserved'::jsonb->'_work'->>'fence')::uuid,'Visit Paris.',null);
select public.assistant_finish(:'owner',:'request',(:'reserved'::jsonb->'_work'->>'fence')::uuid,'Visit Paris.',null);
select pg_temp.ai_assert((select count(*)=1 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'request'||':commit' and kind='ai_commit' and amount=5));
select pg_temp.ai_assert((select count(*)=0 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'request'||':release'));
-- Missing provider rejects a new request without reserving, while old retries work.
select count(*) as before_unavailable from private.diamond_ledger where user_id=:'owner' \gset
select pg_temp.expect_ai_error(:'owner',:'session',:'conversation',gen_random_uuid(),'No config?','provider_unavailable',false);
select pg_temp.ai_assert((select count(*)=:'before_unavailable' from private.diamond_ledger where user_id=:'owner'));
-- Create a second lease sequentially; one pending per owner is enforced.
select public.assistant_action(:'owner',:'session','submit',jsonb_build_object('conversation_id',:'conversation','request_id',:'expiry_request','question','Rome?'),true,clock_timestamp()+interval '1 hour') as expiry_reserved \gset
-- Expire only this disposable lease; no sleeps.
select available as before_available,reserved as before_reserved,refund_debt as before_debt from private.wallets where user_id=:'owner' \gset
update private.ai_requests set expires_at=clock_timestamp()-interval '1 second' where user_id=:'owner' and request_id=:'expiry_request' and status='pending';
select private.assistant_expire(:'owner');
select public.assistant_finish(:'owner',:'expiry_request',(:'expiry_reserved'::jsonb->'_work'->>'fence')::uuid,'Late answer.',null);
select pg_temp.ai_assert((select status='failed' and answer is null from private.ai_requests where user_id=:'owner' and request_id=:'expiry_request'));
select pg_temp.ai_assert((select count(*)=1 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'expiry_request'||':release' and amount=5));
select pg_temp.ai_assert((select count(*)=0 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'expiry_request'||':commit'));
select pg_temp.ai_assert((select available-:'before_available'+:'before_debt'-refund_debt=5 and reserved=:'before_reserved'-5 from private.wallets where user_id=:'owner'));
-- Third pending lease: revoke then finish; release, never save answer.
select public.assistant_action(:'owner',:'session','submit',jsonb_build_object('conversation_id',:'conversation','request_id',:'revoked_request','question','Oslo?'),true,clock_timestamp()+interval '1 hour') as revoked_reserved \gset
select public.assistant_action(:'owner',:'session','revoke_consent','{}',false);
select public.assistant_finish(:'owner',:'revoked_request',(:'revoked_reserved'::jsonb->'_work'->>'fence')::uuid,'Discard me.',null);
select pg_temp.ai_assert((select status='failed' and answer is null from private.ai_requests where user_id=:'owner' and request_id=:'revoked_request'));
-- A fourth lease's original JWT expiry releases on finish without wallet/history.
select public.assistant_action(:'owner',:'session','accept_consent','{"version":"siliconflow-v1","recipient":"SiliconFlow"}',false);
select public.assistant_action(:'owner',:'session','submit',jsonb_build_object('conversation_id',:'conversation','request_id',:'invalidated_request','question','Tokyo?'),true,clock_timestamp()+interval '1 hour') as invalidated_reserved \gset
update private.ai_requests set token_expires_at=clock_timestamp()-interval '1 second' where user_id=:'owner' and request_id=:'invalidated_request';
select public.assistant_finish(:'owner',:'invalidated_request',(:'invalidated_reserved'::jsonb->'_work'->>'fence')::uuid,'Discard after logout.',null) as invalidated_result \gset
select pg_temp.ai_assert(:'invalidated_result'::jsonb=' {"_invalid_session":true}'::jsonb);
select pg_temp.ai_assert((select count(*)=1 from private.diamond_ledger where user_id=:'owner' and event_key='ai:'||:'invalidated_request'||':release'));
-- An invalid original session must fail closed before projecting history/wallet.
select pg_temp.expect_ai_error(:'owner','00000000-0000-0000-0000-000000000000',:'conversation',:'request','Paris?','invalid_session');
-- Debt may be supplied only by a separately approved fixture; the accounting
-- assertion above is valid with either zero or nonzero refund_debt.
rollback;
