-- UNEXECUTED regression source; catalog checks need a migrated isolated database.
do $$
declare d text;
begin
 if has_function_privilege('authenticated','public.support_action(uuid,uuid,text,jsonb)','EXECUTE') or has_function_privilege('anon','public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamp with time zone)','EXECUTE') then raise exception 'Focus1 privileged RPC exposed';end if;
 if not exists(select 1 from pg_constraint where conrelid='public.content_reports'::regclass and confrelid='public.short_videos'::regclass and confdeltype='n') then raise exception 'Focus2 video report lost on deletion';end if;
 if (select count(*) from pg_constraint where conrelid='private.social_reports'::regclass and confrelid in ('public.profiles'::regclass,'public.social_messages'::regclass) and confdeltype='n')<>2 then raise exception 'Focus2 social report retention broken';end if;
 if not exists(select 1 from pg_trigger where tgrelid='private.social_reports'::regclass and tgname='support_report_classification' and not tgisinternal) then raise exception 'Focus2 message classification missing';end if;
 select pg_get_functiondef('public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamp with time zone)'::regprocedure) into d;
 if position('pg_advisory_xact_lock' in d)=0 or position('for update' in d)=0 then raise exception 'Focus4 missing race serialization';end if;
 if has_table_privilege('authenticated','private.support_review_audit','SELECT') then raise exception 'Focus4 private audit exposed';end if;
end $$;
-- Acceptance requiring real authorized test identities (not executed/provisioned here):
-- Focus2: list/detail as A never returns B; delete target, retain A report reason/status and immutable message target_type.
-- Focus3: equal timestamp + UUID across both sources paginate once each, preserving timestamp microseconds.
-- Focus4: concurrent identical operation UUID commits one audit/action; changed payload conflicts;
-- terminal changes, self restriction, missing target, pending/uncommitted video and >365d bans reject atomically.

-- Integration SOURCE ONLY. Requires explicit, pre-existing isolated database identities
-- and reports via kiko.regression.* session settings. No fixture creation here.
-- All review changes below are rolled back. Never run against production.
begin;
do $$
declare a uuid:=current_setting('kiko.regression.owner_a')::uuid; sa uuid:=current_setting('kiko.regression.session_a')::uuid;
 b uuid:=current_setting('kiko.regression.owner_b')::uuid; foreign_id uuid:=current_setting('kiko.regression.foreign_report')::uuid;
 own_id uuid:=current_setting('kiko.regression.own_video_report')::uuid; op uuid:=gen_random_uuid(); page jsonb; first_result jsonb; second_result jsonb; rejected boolean:=false;
begin
 page:=public.support_action(a,sa,'reports','{}');
 if exists(select 1 from jsonb_array_elements(page->'items') x where x ?| array['user_id','video_id','author_id','message_id','private_note','operator_id']) then raise exception 'Focus2 sensitive projection';end if;
 begin perform public.support_action(a,sa,'report',jsonb_build_object('id',foreign_id,'source','video'));exception when others then if sqlerrm<>'not_found' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'Focus2 other owner detail leaked';end if;
 first_result:=public.support_review_report(op,'video',own_id,'pending','resolved','none','regression','status-only regression',null);
 second_result:=public.support_review_report(op,'video',own_id,'pending','resolved','none','regression','status-only regression',null);
 if first_result<>second_result or (select count(*) from private.support_review_audit where operation_id=op)<>1 then raise exception 'Focus4 idempotent retry mismatch';end if;
 rejected:=false;
 begin perform public.support_review_report(op,'video',own_id,'pending','resolved','none','regression','changed payload',null);exception when others then if sqlerrm<>'operation_conflict' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'Focus4 UUID payload conflict accepted';end if;
 rejected:=false;
 begin perform public.support_review_report(gen_random_uuid(),'video',own_id,'pending','dismissed','none','regression','terminal CAS',null);exception when others then if sqlerrm<>'status_conflict' then raise;end if;rejected:=true;end;
 if not rejected then raise exception 'Focus4 terminal status overwritten';end if;
end $$;
rollback;

-- Focus4 own-message forgery: harness supplies a pending social message report whose
-- stored author is the peer but actual retained message sender is the reporter.
begin;
do $$
declare ident uuid:=current_setting('kiko.regression.own_message_forgery')::uuid; rejected boolean:=false; before_audit bigint;
begin
 select count(*) into before_audit from private.support_review_audit;
 begin perform public.support_review_report(gen_random_uuid(),'social',ident,'pending','resolved','restrict_account','regression','sender guard',clock_timestamp()+interval '1 day');
 exception when others then if sqlerrm<>'target_unavailable' then raise;end if;rejected:=true;end;
 if not rejected or (select count(*) from private.support_review_audit)<>before_audit then raise exception 'Focus4 own-message forged restriction accepted';end if;
end $$;
rollback;

-- I1 deterministic concurrency SOURCE ONLY:
-- testI1AuthorDeletionPrecedesRemovalWithoutVideoProfileLockCycle
-- DO NOT execute this file/body in this session or against production.
-- External isolated multi-session harness prerequisites (no fixture creation here):
-- a retained published/committed short_video belonging to removal_author; a pending
-- video report owned by a distinct reporter; no unrelated concurrent writers.
-- Every session sets kiko.regression.removal_author, removal_video, removal_report,
-- removal_operation (one unused UUID), deletion_pid and moderation_pid as needed.
-- Harness extracts the named SQL steps below; these are NOT a sequential script.
-- Schedule: A1 -> start B1 asynchronously -> observe B blocked by A (server lock
-- observation, no fixed sleeps) -> C1 -> A2 -> await B1 -> B2. On any failure,
-- roll back all sessions. B1 must remain pending until A2; an early result fails.
-- A and B acquire no locks outside these steps. No commit is performed.

-- I1_STEP_A1: deletion session A; keep transaction open after this step.
begin;
do $$
declare author uuid:=current_setting('kiko.regression.removal_author')::uuid;
 vid uuid:=current_setting('kiko.regression.removal_video')::uuid;
 rep uuid:=current_setting('kiko.regression.removal_report')::uuid;
begin
 if not exists(select 1 from public.short_videos v join public.content_reports r on r.video_id=v.id where v.id=vid and v.user_id=author and v.status='published' and v.reservation_state='committed' and r.id=rep and r.status='pending' and r.user_id<>author) then raise exception 'I1 isolated harness prerequisites missing';end if;
 perform 1 from public.profiles where id=author for update;
 if not found then raise exception 'I1 author unavailable';end if;
end $$;
-- END_I1_STEP_A1

-- I1_STEP_B1: moderation session B; dispatch asynchronously and leave transaction open.
begin;
do $$
declare op uuid:=current_setting('kiko.regression.removal_operation')::uuid; result jsonb;
begin
 result:=public.support_review_report(op,'video',current_setting('kiko.regression.removal_report')::uuid,'pending','resolved','remove_video','I1-concurrency-regression','isolated source-only schedule',null);
 if result->>'status'<>'resolved' or result->>'outcome'<>'content_removed' then raise exception 'I1 removal result invalid';end if;
 if not exists(select 1 from public.short_videos where id=current_setting('kiko.regression.removal_video')::uuid and status='removed') or (select count(*) from private.support_review_audit where operation_id=op)<>1 then raise exception 'I1 removal/action/audit not atomic';end if;
end $$;
-- END_I1_STEP_B1

-- I1_STEP_C1: observer session C, only after harness observes B blocked by A.
-- The old V->P implementation holds V here: NOWAIT fails deterministically.
-- The corrected P->V implementation waits at P, so V is independently lockable.
begin;
do $$
declare deletion_pid int:=current_setting('kiko.regression.deletion_pid')::int;
 moderation_pid int:=current_setting('kiko.regression.moderation_pid')::int;
begin
 if not deletion_pid=any(pg_catalog.pg_blocking_pids(moderation_pid)) then raise exception 'I1 expected profile-lock wait not observed';end if;
 perform 1 from public.short_videos where id=current_setting('kiko.regression.removal_video')::uuid for update nowait;
 if not found then raise exception 'I1 video disappeared before deletion step';end if;
end $$;
rollback;
-- END_I1_STEP_C1

-- I1_STEP_A2: deletion session A, after C1 completed and released its video lock.
-- Deletion can take video cascade locks while B still waits on the author profile.
-- Rollback restores the isolated target, releases P and lets B1 finish normally.
do $$
begin
 delete from public.profiles where id=current_setting('kiko.regression.removal_author')::uuid;
 if not found then raise exception 'I1 deletion target missing';end if;
 if exists(select 1 from public.short_videos where id=current_setting('kiko.regression.removal_video')::uuid) then raise exception 'I1 cascade did not remove isolated video';end if;
end $$;
rollback;
-- END_I1_STEP_A2

-- I1_STEP_B2: moderation session B, only after B1 completed and asserted its result.
rollback;
-- END_I1_STEP_B2

-- M1 BEHAVIOR SOURCE ONLY / UNEXECUTED. These three independent transactions
-- require an ALREADY migrated, disposable isolated database and a privileged SQL
-- harness able to inspect private tables/delete targets/call support_action.
-- NO fixtures are created here. Never execute this file against production.
-- External harness must extract each named BEGIN..ROLLBACK separately (I1 above
-- retains its own multi-session schedule). Set every listed kiko.regression.*
-- setting explicitly from pre-existing isolated identities/targets/reports; no
-- defaults or discovery of arbitrary targets. No unrelated concurrent writers.
-- On any error the harness MUST ROLLBACK the open transaction; never COMMIT.

-- testM1PhysicalTargetDeletionRetainsOwnerSafeDetailAndMessageClassification
-- Required settings: retention_owner, retention_session (live original reporter),
-- retention_video, retention_video_report, retention_message,
-- retention_message_report, retention_author, retention_user_report.
-- The three reports must belong to retention_owner and reference those exact
-- targets. Message sender must equal its report author, distinct from owner;
-- retention_author must be another non-reporter profile. Status/reason/details
-- must already be populated; no updates to manufacture prerequisite state.
begin;
do $$
declare
 owner_id uuid:=current_setting('kiko.regression.retention_owner')::uuid;
 session_id uuid:=current_setting('kiko.regression.retention_session')::uuid;
 vid uuid:=current_setting('kiko.regression.retention_video')::uuid;
 msg uuid:=current_setting('kiko.regression.retention_message')::uuid;
 author uuid:=current_setting('kiko.regression.retention_author')::uuid;
 video_report uuid:=current_setting('kiko.regression.retention_video_report')::uuid;
 message_report uuid:=current_setting('kiko.regression.retention_message_report')::uuid;
 user_report uuid:=current_setting('kiko.regression.retention_user_report')::uuid;
 r record; expected jsonb; before_detail jsonb; after_detail jsonb;
begin
 if private.social_live(owner_id,session_id) is not true or author is null or author=owner_id
 or message_report is null or user_report is null or message_report=user_report then
  raise exception 'M1 retention identity prerequisites missing';
 end if;
 if not exists(select 1 from public.content_reports cr join public.short_videos v on v.id=cr.video_id
   where cr.id=video_report and cr.user_id=owner_id and v.id=vid and v.user_id<>owner_id)
 or not exists(select 1 from private.social_reports sr join public.social_messages m on m.id=sr.message_id
   where sr.id=message_report and sr.user_id=owner_id and m.id=msg and sr.target_type='message'
   and sr.author_id=m.sender_id and m.sender_id<>owner_id and m.sender_id<>author)
 or not exists(select 1 from private.social_reports sr join public.profiles p on p.id=sr.author_id
   where sr.id=user_report and sr.user_id=owner_id and p.id=author and sr.message_id is null and sr.target_type='user') then
  raise exception 'M1 retention exact pre-existing target/report prerequisites missing';
 end if;
 -- Independent physical deletions; expected projection is captured from stored
 -- report fields, not the union view, before each actual RPC/deletion/RPC chain.
 for r in select * from (values ('video',video_report,'video'),
   ('social',message_report,'message'),('social',user_report,'user')) as cases(source,id,target_type)
 loop
  if r.source='video' then
   select jsonb_build_object('id',cr.id,'source','video','target_type','video','reason',cr.reason,
    'details',cr.details,'created_at',cr.created_at,'status',cr.status,'reviewed_at',cr.reviewed_at,'outcome',cr.outcome)
    into expected from public.content_reports cr where cr.id=r.id and cr.user_id=owner_id;
  else
   select jsonb_build_object('id',sr.id,'source','social','target_type',sr.target_type,'reason',sr.reason,
    'details',sr.details,'created_at',sr.created_at,'status',sr.status,'reviewed_at',sr.reviewed_at,'outcome',sr.outcome)
    into expected from private.social_reports sr where sr.id=r.id and sr.user_id=owner_id;
  end if;
  if expected is null or expected->>'reason' is null or expected->>'status' is null
   or coalesce(char_length(expected->>'details'),0)=0 or expected->>'target_type' is distinct from r.target_type then
   raise exception 'M1 retention populated report prerequisites missing: %',r.target_type;
  end if;
  before_detail:=public.support_action(owner_id,session_id,'report',jsonb_build_object('source',r.source,'id',r.id));
  if before_detail is distinct from jsonb_build_object('report',expected) then
   raise exception 'M1 retention original owner safe projection mismatch: %',r.target_type;
  end if;
  if r.target_type='video' then
   delete from public.short_videos where id=vid;
   if not found then raise exception 'M1 video physical deletion missing';end if;
   if exists(select 1 from public.short_videos where id=vid)
    or not exists(select 1 from public.content_reports where id=video_report and user_id=owner_id and video_id is null) then
    raise exception 'M1 video SET NULL did not retain original reporter';
   end if;
  elsif r.target_type='message' then
   delete from public.social_messages where id=msg;
   if not found then raise exception 'M1 message physical deletion missing';end if;
   if exists(select 1 from public.social_messages where id=msg)
    or not exists(select 1 from private.social_reports where id=message_report and user_id=owner_id and message_id is null and target_type='message') then
    raise exception 'M1 message SET NULL reclassified or erased report';
   end if;
  else
   delete from public.profiles where id=author;
   if not found then raise exception 'M1 user target physical deletion missing';end if;
   if exists(select 1 from public.profiles where id=author)
    or not exists(select 1 from private.social_reports where id=user_report and user_id=owner_id and author_id is null and target_type='user') then
    raise exception 'M1 user SET NULL did not retain classification/reporter';
   end if;
  end if;
  after_detail:=public.support_action(owner_id,session_id,'report',jsonb_build_object('source',r.source,'id',r.id));
  -- Exact allowed projection: unchanged id/source/type/reason/details/status,
  -- timestamps/outcome; any owner, target, content or operator field also fails.
  if after_detail is distinct from jsonb_build_object('report',expected)
   or after_detail is distinct from before_detail then
   raise exception 'M1 retained owner detail changed/leaked after % deletion',r.target_type;
  end if;
 end loop;
end $$;
rollback;

-- testM1ReporterDeletionCascadesReportsDistinctFromTargetRetention
-- Required settings: cascade_owner, cascade_session (live reporter),
-- cascade_video_report, cascade_user_report, cascade_video, cascade_author.
-- Two pre-existing reports (video + social user) by this isolated reporter;
-- both targets must belong to other identities and survive reporter deletion.
-- Separate transaction from target-retention case: deleting the reporter profile
-- tests user_id CASCADE, not the nullable target FK. No post-delete RPC can use
-- the now-invalid reporter session; assert base-table absence instead.
begin;
do $$
declare
 owner_id uuid:=current_setting('kiko.regression.cascade_owner')::uuid;
 session_id uuid:=current_setting('kiko.regression.cascade_session')::uuid;
 video_report uuid:=current_setting('kiko.regression.cascade_video_report')::uuid;
 user_report uuid:=current_setting('kiko.regression.cascade_user_report')::uuid;
 vid uuid:=current_setting('kiko.regression.cascade_video')::uuid;
 author uuid:=current_setting('kiko.regression.cascade_author')::uuid;
begin
 if private.social_live(owner_id,session_id) is not true
 or not exists(select 1 from public.content_reports cr join public.short_videos v on v.id=cr.video_id
   where cr.id=video_report and cr.user_id=owner_id and v.id=vid and v.user_id<>owner_id)
 or not exists(select 1 from private.social_reports sr join public.profiles p on p.id=sr.author_id
   where sr.id=user_report and sr.user_id=owner_id and p.id=author and p.id<>owner_id
   and sr.message_id is null and sr.target_type='user') then
  raise exception 'M1 reporter cascade exact isolated prerequisites missing';
 end if;
 perform public.support_action(owner_id,session_id,'report',jsonb_build_object('source','video','id',video_report));
 perform public.support_action(owner_id,session_id,'report',jsonb_build_object('source','social','id',user_report));
 delete from public.profiles where id=owner_id;
 if not found then raise exception 'M1 reporter physical deletion missing';end if;
 if exists(select 1 from public.profiles where id=owner_id)
 or exists(select 1 from public.content_reports where id=video_report or user_id=owner_id)
 or exists(select 1 from private.social_reports where id=user_report or user_id=owner_id) then
  raise exception 'M1 reporter deletion failed to CASCADE both report sources';
 end if;
 if not exists(select 1 from public.short_videos where id=vid)
 or not exists(select 1 from public.profiles where id=author) then
  raise exception 'M1 reporter cascade unexpectedly deleted other-owner targets';
 end if;
end $$;
rollback;

-- testM1CrossSourceSameUUIDMicrosecondCursorBoundaryExactlyOnce
-- Required settings: collision_owner, collision_session (live owner),
-- collision_report (one UUID shared by BOTH sources), collision_timestamp
-- (explicit timestamptz string with nonzero sub-millisecond microseconds).
-- This owner has EXACTLY two reports total: one video + one social, each with
-- that UUID and exact timestamp. This isolates the one-item page boundary.
-- The external harness supplies this state; this body never inserts/updates it.
begin;
do $$
declare
 owner_id uuid:=current_setting('kiko.regression.collision_owner')::uuid;
 session_id uuid:=current_setting('kiko.regression.collision_session')::uuid;
 report_id uuid:=current_setting('kiko.regression.collision_report')::uuid;
 stamp timestamptz:=current_setting('kiko.regression.collision_timestamp')::timestamptz;
 first_page jsonb; second_page jsonb; cursor_value jsonb; item jsonb; combined jsonb;
begin
 if private.social_live(owner_id,session_id) is not true or report_id is null or stamp is null
 or date_trunc('milliseconds',stamp)=stamp
 or (select count(*) from public.content_reports where user_id=owner_id)<>1
 or (select count(*) from private.social_reports where user_id=owner_id)<>1
 or not exists(select 1 from public.content_reports where user_id=owner_id and id=report_id and created_at=stamp)
 or not exists(select 1 from private.social_reports where user_id=owner_id and id=report_id and created_at=stamp) then
  raise exception 'M1 collision exact same-owner/UUID/microsecond prerequisites missing';
 end if;
 first_page:=public.support_action(owner_id,session_id,'reports',jsonb_build_object('limit',1));
 if jsonb_typeof(first_page->'items') is distinct from 'array'
 or jsonb_array_length(first_page->'items') is distinct from 1 then
  raise exception 'M1 collision first one-item page missing';
 end if;
 item:=first_page->'items'->0;
 if item->>'source' is distinct from 'video' or item->>'id' is distinct from report_id::text then
  raise exception 'M1 collision first source ordering incorrect';
 end if;
 cursor_value:=first_page->'next_cursor';
 if jsonb_typeof(cursor_value) is distinct from 'object'
 or jsonb_typeof(cursor_value->'timestamp') is distinct from 'string'
 or cursor_value->>'id' is distinct from report_id::text
 or cursor_value->>'source' is distinct from 'video'
 or (cursor_value->>'timestamp')::timestamptz is distinct from stamp
 or cursor_value->'timestamp' is distinct from item->'created_at' then
  raise exception 'M1 collision actual RPC cursor lost source/UUID/timestamp precision';
 end if;
 -- Pass actual RPC JSON through unchanged; never construct a continuation tuple.
 second_page:=public.support_action(owner_id,session_id,'reports',jsonb_build_object('limit',1,'cursor',cursor_value));
 if jsonb_typeof(second_page->'items') is distinct from 'array'
 or jsonb_array_length(second_page->'items') is distinct from 1
 or second_page ? 'next_cursor' then
  raise exception 'M1 collision second/terminal one-item page incorrect';
 end if;
 item:=second_page->'items'->0;
 if item->>'source' is distinct from 'social' or item->>'id' is distinct from report_id::text then
  raise exception 'M1 collision boundary skipped/duplicated cross-source identity';
 end if;
 combined:=(first_page->'items')||(second_page->'items');
 if (select count(*) from jsonb_array_elements(combined) x where x->>'id'=report_id::text and x->>'source'='video')<>1
 or (select count(*) from jsonb_array_elements(combined) x where x->>'id'=report_id::text and x->>'source'='social')<>1
 or exists(select 1 from jsonb_array_elements(combined) x where jsonb_typeof(x->'created_at') is distinct from 'string'
   or (x->>'created_at')::timestamptz is distinct from stamp) then
  raise exception 'M1 collision identities not exactly once with lossless microseconds';
 end if;
end $$;
rollback;
