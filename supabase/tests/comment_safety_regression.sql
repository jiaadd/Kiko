-- Isolated disposable regression fixture only. The JS harness creates real schema
-- from existing migrations, loads this seed once, and runs each CASE independently.
-- Never run against production: four generated identities, local fixture media only.
insert into auth.users(id) select ('10000000-0000-4000-8000-00000000000'||n)::uuid from generate_series(1,4) n;
insert into public.profiles(id,display_name) select id,'Fixture traveler' from auth.users;
insert into auth.sessions(id,user_id) select ('20000000-0000-4000-8000-00000000000'||n)::uuid,('10000000-0000-4000-8000-00000000000'||n)::uuid from generate_series(1,4) n;
insert into public.short_videos(id,user_id,caption,status,published_at,video_path,cover_path,duration_seconds,width,height,video_bytes,cover_bytes,media_ready,reservation_state)
select ('30000000-0000-4000-8000-00000000000'||n)::uuid,'10000000-0000-4000-8000-000000000003','Travel fixture',case when n=3 then 'pending' else 'published' end,now(),'fixture/'||n||'.mp4','fixture/'||n||'.jpg',2,1,1,12,3,true,'committed' from generate_series(1,3) n;
insert into public.video_comments(id,video_id,user_id,body) values
('40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','Beautiful views'),
('40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000002','Another comment'),
('40000000-0000-4000-8000-000000000003','30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','My own comment'),
('40000000-0000-4000-8000-000000000004','30000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000002','Hidden pending comment');

create function pg_temp.report_comment(target_comment uuid default '40000000-0000-4000-8000-000000000001',report uuid default '50000000-0000-4000-8000-000000000001',reason text default 'harassment',details text default 'Specific concern') returns jsonb language sql as $$
 select public.community_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report_comment',jsonb_build_object('comment_id',target_comment,'report_id',report,'reason',reason,'details',details));
$$;
create function pg_temp.expect_error(statement text,expected text) returns void language plpgsql as $$
 declare rejected boolean:=false;begin
 begin execute statement;exception when others then if sqlerrm<>expected then raise exception 'Expected %, got %',expected,sqlerrm;end if;rejected:=true;end;
 if not rejected then raise exception 'Expected rejection: %',expected;end if;end;
$$;

-- CASE reports actual comment once; My Reports is owner private and keeps social identity
begin;
do $$ declare result jsonb; detail jsonb; denied boolean:=false; begin
 result:=public.community_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report_comment','{"comment_id":"40000000-0000-4000-8000-000000000001","report_id":"50000000-0000-4000-8000-000000000001","reason":"harassment","details":"A specific comment"}');
 if result<>'{"ok":true}'::jsonb then raise exception 'comment report receipt';end if;
 perform public.community_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report_comment','{"comment_id":"40000000-0000-4000-8000-000000000001","report_id":"50000000-0000-4000-8000-000000000001","reason":"harassment","details":"A specific comment"}');
 if (select count(*) from private.social_reports where id='50000000-0000-4000-8000-000000000001')<>1 or not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and comment_id='40000000-0000-4000-8000-000000000001' and author_id='10000000-0000-4000-8000-000000000002' and target_type='comment' and message_id is null) then raise exception 'actual comment target not bound';end if;
 detail:=public.support_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report','{"source":"social","id":"50000000-0000-4000-8000-000000000001"}');
 if detail->'report'->>'target_type'<>'comment' or detail->'report'->>'source'<>'social' or (detail->'report') ?| array['user_id','comment_id','author_id','message_id','body','private_note'] then raise exception 'owner progress leaks target data';end if;
 begin perform public.support_action('10000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','report','{"source":"social","id":"50000000-0000-4000-8000-000000000001"}');exception when others then if sqlerrm<>'not_found' then raise;end if;denied:=true;end;
 if not denied then raise exception 'foreign report readable';end if;
 end $$;
rollback;

-- CASE severe text blocked at direct INSERT and UPDATE while ordinary travel survives
begin;
do $$ declare txt text; denied boolean; begin
 foreach txt in array array['I will kill you','I WILL RAPE YOU','k.i.l.l y.o.u.r.s.e.l.f','ＦＵＣＫ ＹＯＵ','f u c k you','you are a nigger','child porn for sale',U&'I will k\200Bill you'] loop
 denied:=false;
 begin insert into public.video_comments(id,video_id,user_id,body) values(gen_random_uuid(),'30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002',txt);exception when others then if sqlerrm<>'content_not_allowed' then raise;end if;denied:=true;end;
 if not denied then raise exception 'severe insert permitted: %',txt;end if;
 denied:=false;
 begin update public.video_comments set body=txt where id='40000000-0000-4000-8000-000000000001';exception when others then if sqlerrm<>'content_not_allowed' then raise;end if;denied:=true;end;
 if not denied then raise exception 'severe edit permitted';end if;
 end loop;
 foreach txt in array array['Beautiful views in Scunthorpe','We walked along the canal in Essex.','Visit the Penistone railway station.','The beach in Niger was lovely.','Our guide said "Hell, Norway" is a real place.','I took a shot of the sunset.','Classic architecture and wonderful food','Killing time before the train arrives','Pornic is a lovely French seaside town.'] loop
 insert into public.video_comments(id,video_id,user_id,body) values(gen_random_uuid(),'30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002',txt);
 end loop;
 denied:=false;begin update public.short_videos set caption='I will kill you' where id='30000000-0000-4000-8000-000000000001';exception when others then if sqlerrm<>'content_not_allowed' then raise;end if;denied:=true;end;
 if not denied then raise exception 'caption filter bypassed';end if;
 update public.short_videos set caption='Sunset in Pornic and Scunthorpe' where id='30000000-0000-4000-8000-000000000001';
 end $$;
rollback;

-- CASE retry UUID cannot retarget another comment or collide with a legacy user report
begin;
do $$ begin
 perform pg_temp.report_comment();
 perform pg_temp.expect_error($q$select pg_temp.report_comment('40000000-0000-4000-8000-000000000002')$q$,'report_conflict');
 perform pg_temp.expect_error($q$select pg_temp.report_comment(reason=>'spam')$q$,'report_conflict');
 perform pg_temp.expect_error($q$select pg_temp.report_comment(details=>'Changed')$q$,'report_conflict');
 perform public.social_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report_user','{"author_id":"10000000-0000-4000-8000-000000000002","id":"50000000-0000-4000-8000-000000000002","reason":"other","details":"Legacy user report"}');
 perform pg_temp.expect_error($q$select pg_temp.report_comment(report=>'50000000-0000-4000-8000-000000000002')$q$,'report_conflict');
 if (select count(*) from private.social_reports)<>2 then raise exception 'UUID collision created duplicate';end if;
 end $$;
rollback;

-- CASE own missing pending blocked deleted and expired-session targets reject atomically
begin;
do $$ begin
 perform pg_temp.expect_error($q$select pg_temp.report_comment('40000000-0000-4000-8000-000000000003')$q$,'comment_unavailable');
 perform pg_temp.expect_error($q$select pg_temp.report_comment('40000000-0000-4000-8000-000000000009')$q$,'comment_unavailable');
 perform pg_temp.expect_error($q$select pg_temp.report_comment('40000000-0000-4000-8000-000000000004')$q$,'comment_unavailable');
 insert into public.user_blocks(user_id,author_id) values('10000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001');
 perform pg_temp.expect_error($q$select pg_temp.report_comment()$q$,'comment_unavailable');
 delete from public.user_blocks;
 insert into public.user_blocks(user_id,author_id) values('10000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001');
 perform pg_temp.expect_error($q$select pg_temp.report_comment()$q$,'comment_unavailable');
 delete from public.user_blocks;
 update public.video_comments set deleted_at=now() where id='40000000-0000-4000-8000-000000000001';
 perform pg_temp.expect_error($q$select pg_temp.report_comment()$q$,'comment_unavailable');
 update auth.sessions set not_after=now()-interval '1 second' where id='20000000-0000-4000-8000-000000000001';
 perform pg_temp.expect_error($q$select pg_temp.report_comment()$q$,'invalid_session');
 if exists(select 1 from private.social_reports) then raise exception 'rejection persisted report';end if;
 end $$;
rollback;

-- CASE trusted queue and detail expose actual pending comment only to operator role
begin;
do $$ declare page jsonb; detail jsonb;begin
 perform pg_temp.report_comment();
 page:=public.support_operator_reports('reports','{"status":"pending","limit":1}');
 if jsonb_array_length(page->'items')<>1 or page->'items'->0->>'target_type'<>'comment' then raise exception 'pending operator queue missing';end if;
 detail:=public.support_operator_reports('report','{"source":"social","id":"50000000-0000-4000-8000-000000000001"}');
 if detail->'report'->'target'->>'comment_id'<>'40000000-0000-4000-8000-000000000001' or detail->'report'->'target'->>'author_id'<>'10000000-0000-4000-8000-000000000002' or detail->'report'->'target'->>'body'<>'Beautiful views' then raise exception 'operator evidence misbound';end if;
 if has_function_privilege('anon','public.support_operator_reports(text,jsonb)','EXECUTE') or has_function_privilege('authenticated','public.support_operator_reports(text,jsonb)','EXECUTE') or not has_function_privilege('service_role','public.support_operator_reports(text,jsonb)','EXECUTE') then raise exception 'operator privilege boundary';end if;
 end $$;
rollback;

-- CASE comment removal CAS audit and operation UUID retry remain atomic after target erasure
begin;
do $$ declare first_result jsonb; second_result jsonb;begin
 perform pg_temp.report_comment();
 first_result:=public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','Remove reported comment only',null);
 if first_result->>'outcome'<>'content_removed' or not exists(select 1 from public.video_comments where id='40000000-0000-4000-8000-000000000001' and deleted_at is not null) then raise exception 'comment not removed';end if;
 second_result:=public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','Remove reported comment only',null);
 if first_result<>second_result or (select count(*) from private.support_review_audit)<>1 then raise exception 'review retry reapplied';end if;
 if not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and status='resolved' and comment_id is null and author_id='10000000-0000-4000-8000-000000000002' and target_type='comment') then raise exception 'comment pointer or accused binding incorrect';end if;
 perform pg_temp.expect_error($q$select public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','Changed payload',null)$q$,'operation_conflict');
 perform pg_temp.expect_error($q$select public.support_review_report(gen_random_uuid(),'social','50000000-0000-4000-8000-000000000001','pending','dismissed','none','regression','stale status',null)$q$,'status_conflict');
 perform pg_temp.expect_error($q$update private.support_review_audit set private_note='changed'$q$,'audit_immutable');
 end $$;
rollback;

-- CASE target deletion preserves pending progress and never auto resolves other reporters
begin;
do $$ declare detail jsonb;begin
 perform pg_temp.report_comment();
 perform public.community_action('10000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','delete_comment','{"comment_id":"40000000-0000-4000-8000-000000000001"}');
 detail:=public.support_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report','{"source":"social","id":"50000000-0000-4000-8000-000000000001"}');
 if detail->'report'->>'status'<>'pending' or detail->'report'->>'target_type'<>'comment' then raise exception 'target erasure auto-resolved report';end if;
 if exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and comment_id is not null) then raise exception 'stale comment pointer';end if;
 perform pg_temp.expect_error($q$select pg_temp.report_comment()$q$,'comment_unavailable');
 perform pg_temp.expect_error($q$select pg_temp.report_comment('40000000-0000-4000-8000-000000000002')$q$,'report_conflict');
 perform pg_temp.expect_error($q$select public.support_review_report(gen_random_uuid(),'social','50000000-0000-4000-8000-000000000001','pending','resolved','restrict_account','regression','deleted target',now()+interval '1 day')$q$,'target_unavailable');
 perform public.support_review_report(gen_random_uuid(),'social','50000000-0000-4000-8000-000000000001','pending','dismissed','none','regression','Deleted target can be dismissed',null);
 end $$;
rollback;

-- CASE physical comment and parent-video deletion erase target pointers but preserve report classification
begin;
do $$ begin
 perform pg_temp.report_comment();
 delete from public.video_comments where id='40000000-0000-4000-8000-000000000001';
 if not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and comment_id is null and author_id='10000000-0000-4000-8000-000000000002' and target_type='comment' and status='pending') then raise exception 'physical comment retention broken';end if;
 perform pg_temp.report_comment('40000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000002');
 delete from public.short_videos where id='30000000-0000-4000-8000-000000000002';
 if not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000002' and comment_id is null and author_id='10000000-0000-4000-8000-000000000002' and target_type='comment' and status='pending') then raise exception 'parent cascade retained stale target';end if;
 end $$;
rollback;

-- CASE restrict_account targets actual commenter and rejects forged comment-author mappings
begin;
do $$ declare expiry timestamptz:=now()+interval '1 day'; r jsonb;begin
 perform pg_temp.report_comment();
 r:=public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','restrict_account','regression','Actual commenter',expiry);
 if r->>'outcome'<>'action_taken' or (select banned_until from auth.users where id='10000000-0000-4000-8000-000000000002')<>expiry or (select banned_until from auth.users where id='10000000-0000-4000-8000-000000000003') is not null then raise exception 'restriction targeted video owner';end if;
 perform pg_temp.expect_error($q$update private.social_reports set author_id='10000000-0000-4000-8000-000000000003' where id='50000000-0000-4000-8000-000000000001'$q$,'report_conflict');
 end $$;
rollback;

-- CASE reporter and author deletion follow separate cascade and target-erasure rules
begin;
do $$ begin
 perform pg_temp.report_comment();
 delete from auth.users where id='10000000-0000-4000-8000-000000000002';
 if exists(select 1 from public.video_comments where user_id='10000000-0000-4000-8000-000000000002') or not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and comment_id is null and author_id is null and status='pending') then raise exception 'author deletion did not erase target';end if;
 delete from auth.users where id='10000000-0000-4000-8000-000000000001';
 if exists(select 1 from private.social_reports) or exists(select 1 from public.video_comments where user_id='10000000-0000-4000-8000-000000000001') then raise exception 'reporter comments/reports survived cascade';end if;
 end $$;
rollback;

-- CASE service-only legacy APIs cursor and erased-operation safeguard remain intact
begin;
do $$ declare page jsonb; next_page jsonb;begin
 perform pg_temp.report_comment();
 perform public.community_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report','{"id":"30000000-0000-4000-8000-000000000001","report_id":"50000000-0000-4000-8000-000000000001","reason":"other","details":"Legacy video report"}');
 update private.social_reports set created_at='2026-12-04T00:00:00.123456Z';update public.content_reports set created_at='2026-12-04T00:00:00.123456Z';
 page:=public.support_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','reports','{"limit":1}');
 next_page:=public.support_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','reports',jsonb_build_object('limit',1,'cursor',page->'next_cursor'));
 if page->'items'->0->>'source'<>'video' or next_page->'items'->0->>'source'<>'social' or (page->'next_cursor'->>'timestamp')::timestamptz<>'2026-12-04T00:00:00.123456Z'::timestamptz then raise exception 'existing cross-source cursor broken';end if;
 insert into private.support_erased_operations values(private.account_deletion_hash('60000000-0000-4000-8000-000000000001'));
 perform pg_temp.expect_error($q$select public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','dismissed','none','regression','Erased audit UUID',null)$q$,'operation_expired');
 if has_function_privilege('authenticated','public.community_action(uuid,uuid,text,jsonb)','EXECUTE') or has_function_privilege('anon','public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz)','EXECUTE') or has_function_privilege('service_role','private.community_action_before_comment_safety(uuid,uuid,text,jsonb)','EXECUTE') or has_table_privilege('authenticated','private.social_reports','SELECT') then raise exception 'privilege widened';end if;
 end $$;
rollback;

-- CASE actual account purge erases previously removed-comment author audit and retires operation UUID
begin;
do $$ declare result jsonb;begin
 perform pg_temp.report_comment();
 perform public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','Private note belonging to actual commenter',null);
 if not exists(select 1 from private.social_reports where author_id='10000000-0000-4000-8000-000000000002' and comment_id is null) then raise exception 'active-account private audit binding missing';end if;
 insert into private.account_deletion_jobs(request_id,user_id,lease_token,lease_until)
 values('70000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','80000000-0000-4000-8000-000000000001',now()+interval '1 hour');
 result:=public.account_deletion_step('70000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001','purge','{}');
 if result->>'phase'<>'purged' or exists(select 1 from auth.users where id='10000000-0000-4000-8000-000000000002') or exists(select 1 from private.support_review_audit where operation_id='60000000-0000-4000-8000-000000000001') then raise exception 'actual account worker did not erase private note/account';end if;
 if not exists(select 1 from private.social_reports where id='50000000-0000-4000-8000-000000000001' and author_id is null and comment_id is null and status='resolved') then raise exception 'remaining reporter progress corrupted';end if;
 perform pg_temp.expect_error($q$select public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','Private note belonging to actual commenter',null)$q$,'operation_expired');
 end $$;
rollback;

-- CASE actual reporter account purge erases sent comments own reports and private review notes
begin;
do $$ declare result jsonb;begin
 perform pg_temp.report_comment();
 perform public.support_review_report('60000000-0000-4000-8000-000000000001','social','50000000-0000-4000-8000-000000000001','pending','dismissed','none','regression','Reporter-linked private note',null);
 insert into private.account_deletion_jobs(request_id,user_id,lease_token,lease_until)
 values('70000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',now()+interval '1 hour');
 result:=public.account_deletion_step('70000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001','purge','{}');
 if result->>'phase'<>'purged' or exists(select 1 from private.social_reports where user_id='10000000-0000-4000-8000-000000000001') or exists(select 1 from public.video_comments where user_id='10000000-0000-4000-8000-000000000001') or exists(select 1 from private.support_review_audit) then raise exception 'actual reporter purge retained data';end if;
 if not exists(select 1 from public.video_comments where id='40000000-0000-4000-8000-000000000001') then raise exception 'reporter erasure removed another author comment';end if;
 end $$;
rollback;

-- CASE forged retained comment author is rejected by operator action even if classification is bypassed
begin;
do $$ begin
 perform pg_temp.report_comment();
 alter table private.social_reports disable trigger support_report_classification;
 update private.social_reports set author_id='10000000-0000-4000-8000-000000000004' where id='50000000-0000-4000-8000-000000000001';
 alter table private.social_reports enable trigger support_report_classification;
 perform pg_temp.expect_error($q$select public.support_review_report(gen_random_uuid(),'social','50000000-0000-4000-8000-000000000001','pending','resolved','restrict_account','regression','forged author',now()+interval '1 day')$q$,'target_unavailable');
 perform pg_temp.expect_error($q$select public.support_review_report(gen_random_uuid(),'social','50000000-0000-4000-8000-000000000001','pending','resolved','remove_comment','regression','forged author',null)$q$,'target_unavailable');
 if exists(select 1 from auth.users where banned_until is not null) or exists(select 1 from private.support_review_audit) or exists(select 1 from public.video_comments where id='40000000-0000-4000-8000-000000000001' and deleted_at is not null) then raise exception 'forgery had side effects';end if;
 end $$;
rollback;

-- CASE report daily limit allows exact retry; malformed SQL and unavailable accounts cannot bypass
begin;
do $$ declare i int; begin
 perform pg_temp.report_comment();
 for i in 1..19 loop perform pg_temp.report_comment(report=>gen_random_uuid());end loop;
 perform pg_temp.report_comment();
 perform pg_temp.expect_error($q$select pg_temp.report_comment(report=>gen_random_uuid())$q$,'rate_limited');
 perform pg_temp.expect_error($q$select public.community_action('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','report_comment','{"comment_id":"40000000-0000-4000-8000-000000000001","report_id":"50000000-0000-4000-8000-000000000001","reason":"other","details":{},"author_id":"10000000-0000-4000-8000-000000000003"}')$q$,'invalid_input');
 update auth.users set banned_until=now()+interval '1 day' where id='10000000-0000-4000-8000-000000000002';
 perform pg_temp.expect_error($q$select pg_temp.report_comment(report=>gen_random_uuid())$q$,'comment_unavailable');
 update auth.users set banned_until=null where id='10000000-0000-4000-8000-000000000002';
 insert into private.account_deletion_jobs(request_id,user_id) values(gen_random_uuid(),'10000000-0000-4000-8000-000000000002');
 perform pg_temp.expect_error($q$select pg_temp.report_comment(report=>gen_random_uuid())$q$,'comment_unavailable');
 end $$;
rollback;
