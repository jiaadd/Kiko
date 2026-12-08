-- Module 6: authenticated owner-only support reads and trusted, audited review.
alter table public.content_reports add column reviewed_at timestamptz, add column outcome text check(outcome in ('reviewed','content_removed','action_taken','no_violation'));
alter table public.content_reports alter column video_id drop not null;
alter table public.content_reports drop constraint content_reports_video_id_fkey;
alter table public.content_reports add constraint content_reports_video_id_fkey foreign key(video_id) references public.short_videos(id) on delete set null;
alter table private.social_reports add column status text not null default 'pending' check(status in ('pending','reviewing','resolved','dismissed')), add column reviewed_at timestamptz, add column outcome text check(outcome in ('reviewed','content_removed','action_taken','no_violation')), add column target_type text;
update private.social_reports set target_type=case when message_id is null then 'user' else 'message' end;
alter table private.social_reports alter column target_type set not null;
alter table private.social_reports add constraint support_target_type check(target_type in ('user','message'));
alter table private.social_reports drop constraint social_reports_author_id_fkey, drop constraint social_reports_message_id_fkey;
alter table private.social_reports add constraint social_reports_author_id_fkey foreign key(author_id) references public.profiles(id) on delete set null, add constraint social_reports_message_id_fkey foreign key(message_id) references public.social_messages(id) on delete set null;
create function private.support_classify_report() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' then new.target_type:=case when new.message_id is null then 'user' else 'message' end;
 elsif new.target_type is distinct from old.target_type then raise exception 'invalid_request';end if;
 return new;
end $$;
create trigger support_report_classification before insert or update on private.social_reports for each row execute function private.support_classify_report();
create index support_content_owner_page on public.content_reports(user_id,created_at desc,id desc);
create index support_social_owner_page on private.social_reports(user_id,created_at desc,id desc);
create index support_social_author on private.social_reports(author_id);
create index support_social_message on private.social_reports(message_id);
create table private.support_settings (
 singleton boolean primary key default true check(singleton), support_email text not null check(support_email ~ '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' and support_email !~ '[[:space:][:cntrl:]]' and char_length(support_email)<=254),
 support_url text check(support_url ~ '^https://[^[:space:]]+$'), faqs jsonb not null check(jsonb_typeof(faqs)='array')
);
insert into private.support_settings(support_email,faqs) values('yhxy@kiko.com','[
 {"id":"account","title":"How do I sign in or recover access?","body":"Sign in with your email and password. Use Forgot password on the login screen to request recovery. Contact support if you cannot regain access; never send your password."},
 {"id":"video","title":"Why is my video unavailable?","body":"Uploads must finish before publication. Videos can be unavailable while being reviewed or after removal. Check My videos and retry an interrupted upload from the app."},
 {"id":"diamonds","title":"Where are my Diamonds or purchases?","body":"Check your wallet and daily check-in status. Purchases are credited after server confirmation. For a missing purchase, contact support with your Apple order reference; never send payment card details."},
 {"id":"ai","title":"How does the travel assistant use my questions?","body":"You must allow sharing with OpenAI before sending. Completed replies cost 5 Diamonds. You can review chat history and withdraw consent in the assistant. An interrupted reply may need a status check before retrying."},
 {"id":"reports","title":"How can I follow a report?","body":"Open My Reports to see your video, user and message reports. Pending and reviewing reports await review. Resolved or dismissed reports show a safe outcome without private moderation details."},
 {"id":"blocking","title":"How do I block or unblock someone?","body":"Use Block on their profile or conversation options. Manage blocked people in Settings > Blacklist. Blocking and reporting are separate actions."}
]'::jsonb);
create table private.support_review_audit (
 operation_id uuid primary key, payload jsonb not null, source text not null check(source in ('video','social')), report_id uuid not null,
 operator_id text not null check(char_length(btrim(operator_id)) between 1 and 120), private_note text not null check(char_length(private_note)<=2000),
 created_at timestamptz not null default clock_timestamp(), result jsonb not null
);
create function private.support_audit_immutable() returns trigger language plpgsql set search_path='' as $$ begin raise exception 'audit_immutable';end $$;
create trigger support_audit_immutable before update or delete on private.support_review_audit for each row execute function private.support_audit_immutable();
alter table private.support_settings enable row level security;
alter table private.support_review_audit enable row level security;
revoke all on private.support_settings,private.support_review_audit from public,anon,authenticated,service_role;
create view private.support_owner_reports as
 select id,user_id,'video'::text source,'video'::text target_type,reason,details,created_at,status,reviewed_at,outcome from public.content_reports
 union all select id,user_id,'social',target_type,reason,details,created_at,status,reviewed_at,outcome from private.social_reports;
revoke all on private.support_owner_reports from public,anon,authenticated,service_role;
create function public.support_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare lim int; c jsonb; r record; items jsonb:='[]'; last_cursor jsonb; more boolean:=false; n int:=0; result jsonb;
begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'invalid_request';end if;
 if p_action='bootstrap' and p_payload='{}'::jsonb then
 select jsonb_build_object('support_email',support_email,'support_url',support_url,'faqs',faqs) into result from private.support_settings where singleton;
 if result is null then raise exception 'support_unavailable';end if;
 elsif p_action='report' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('id','source')) or p_payload->>'source' not in ('video','social') or p_payload->>'id' is null then raise exception 'invalid_request';end if;
 select to_jsonb(x)-'user_id' into result from private.support_owner_reports x where user_id=p_user_id and id=(p_payload->>'id')::uuid and source=p_payload->>'source';
 if result is null then raise exception 'not_found';end if;result:=jsonb_build_object('report',result);
 elsif p_action='reports' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('cursor','limit')) then raise exception 'invalid_request';end if;
 lim:=coalesce((p_payload->>'limit')::int,20);if lim not between 1 and 20 then raise exception 'invalid_request';end if;
 c:=p_payload->'cursor';
 if c is not null and (jsonb_typeof(c)<>'object' or c->>'timestamp' is null or c->>'id' is null or coalesce(c->>'source','') not in ('video','social') or exists(select 1 from jsonb_object_keys(c) k where k not in ('timestamp','id','source'))) then raise exception 'invalid_request';end if;
 for r in select x.* from private.support_owner_reports x where user_id=p_user_id and (c is null or (created_at,id,source)<((c->>'timestamp')::timestamptz,(c->>'id')::uuid,c->>'source')) order by created_at desc,id desc,source desc limit lim+1 loop
 n:=n+1;if n>lim then more:=true;exit;end if;
 items:=items||jsonb_build_array(to_jsonb(r)-'user_id');last_cursor:=jsonb_build_object('timestamp',r.created_at,'id',r.id,'source',r.source);
 end loop;
 result:=jsonb_build_object('items',items);if more then result:=result||jsonb_build_object('next_cursor',last_cursor);end if;
 else raise exception 'invalid_request';end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;return result;
exception when invalid_text_representation or datetime_field_overflow or invalid_datetime_format then raise exception 'invalid_request';
end $$;
create function public.support_review_report(p_operation_id uuid,p_source text,p_report_id uuid,p_expected_status text,p_new_status text,p_action text,p_operator_id text,p_private_note text,p_restriction_until timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare payload jsonb; prior private.support_review_audit; target uuid; video_author uuid; target_video uuid; target_message uuid; target_kind text; reporter uuid; current_status text; video public.short_videos; banned timestamptz; result jsonb; safe_outcome text; reviewed timestamptz;
begin
 if p_operation_id is null or p_report_id is null or coalesce(p_source,'') not in ('video','social') or coalesce(p_expected_status,'') not in ('pending','reviewing') or coalesce(p_new_status,'') not in ('reviewing','resolved','dismissed') or coalesce(p_action,'') not in ('none','remove_video','restrict_account') or p_operator_id is null or char_length(btrim(p_operator_id)) not between 1 and 120 or p_private_note is null or char_length(p_private_note)>2000 then raise exception 'invalid_request';end if;
 if (p_expected_status='reviewing' and p_new_status='reviewing') or (p_action<>'none' and p_new_status<>'resolved') or (p_action='remove_video' and p_source<>'video') or (p_action<>'restrict_account' and p_restriction_until is not null) then raise exception 'invalid_transition';end if;
 payload:=jsonb_build_object('source',p_source,'report_id',p_report_id,'expected_status',p_expected_status,'new_status',p_new_status,'action',p_action,'operator_id',p_operator_id,'private_note',p_private_note,'restriction_until',p_restriction_until);
 -- Operation mutex precedes all target/report locks; exact retries never reapply actions.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text,6096));
 select * into prior from private.support_review_audit where operation_id=p_operation_id;
 if found then if prior.payload<>payload then raise exception 'operation_conflict';end if;return prior.result;end if;
 -- Read the immutable target reference, lock target FIRST, then lock report.
 -- SET NULL deletion updates acquire the same target-before-report order.
 if p_source='video' then
 select video_id,user_id into target,reporter from public.content_reports where id=p_report_id;
 else select author_id,user_id,message_id,target_type into target,reporter,target_message,target_kind from private.social_reports where id=p_report_id;end if;
 target_video:=case when p_source='video' then target else null end;
 if reporter is null then raise exception 'not_found';end if;
 if p_action='remove_video' then
 -- Updating a video also inserts a social hint whose user FK needs this profile.
 -- Match author deletion's profile -> video -> dependent-report lock order.
 select user_id into video_author from public.short_videos where id=target_video;
 if not found then raise exception 'target_unavailable';end if;
 perform 1 from public.profiles where id=video_author for key share;
 if not found then raise exception 'target_unavailable';end if;
 select * into video from public.short_videos where id=target_video and user_id=video_author for update;
 if not found or video.id is distinct from target_video or video.user_id is distinct from video_author or video.status<>'published' or video.reservation_state<>'committed' then raise exception 'target_unavailable';end if;
 elsif p_action='restrict_account' then
 if p_source='video' then select user_id into target from public.short_videos where id=target;end if;
 if target is null or target=reporter then raise exception 'target_unavailable';end if;
 if p_restriction_until is null or p_restriction_until<=clock_timestamp() or p_restriction_until>clock_timestamp()+interval '365 days' then raise exception 'invalid_restriction';end if;
 select banned_until into banned from auth.users where id=target and deleted_at is null for update;
 if not found then raise exception 'target_unavailable';end if;
 -- Profile FK deletion can SET NULL the report; lock its profile before report too.
 perform 1 from public.profiles where id=target for key share;
 if not found then raise exception 'target_unavailable';end if;
 if p_source='video' then
 perform 1 from public.short_videos where id=target_video and user_id=target for key share;
 if not found then raise exception 'target_unavailable';end if;
 elsif target_kind='message' then
 perform 1 from public.social_messages where id=target_message and sender_id=target and sender_id<>reporter for key share;
 if not found then raise exception 'target_unavailable';end if;
 end if;
 end if;
 if p_source='video' then select status into current_status from public.content_reports where id=p_report_id for update;
 else select status into current_status from private.social_reports where id=p_report_id for update;end if;
 if current_status is null then raise exception 'not_found';end if;
 if current_status<>p_expected_status then raise exception 'status_conflict';end if;
 -- Recheck stored target after locks: deletion may have won before our target lock.
 if p_action='restrict_account' then
 if p_source='video' and not exists(select 1 from public.content_reports where id=p_report_id and video_id=target_video) then raise exception 'target_unavailable';end if;
 if p_source='social' and not exists(select 1 from private.social_reports where id=p_report_id and author_id=target and (target_kind='user' or message_id=target_message)) then raise exception 'target_unavailable';end if;
 end if;
 if p_action='remove_video' then update public.short_videos set status='removed' where id=video.id;
 elsif p_action='restrict_account' then update auth.users set banned_until=greatest(coalesce(banned,p_restriction_until),p_restriction_until) where id=target;end if;
 reviewed:=case when p_new_status in ('resolved','dismissed') then clock_timestamp() else null end;
 safe_outcome:=case when p_new_status='dismissed' then 'no_violation' when p_action='remove_video' then 'content_removed' when p_action='restrict_account' then 'action_taken' when p_new_status='resolved' then 'reviewed' else null end;
 if p_source='video' then update public.content_reports set status=p_new_status,reviewed_at=reviewed,outcome=safe_outcome where id=p_report_id;
 else update private.social_reports set status=p_new_status,reviewed_at=reviewed,outcome=safe_outcome where id=p_report_id;end if;
 result:=jsonb_build_object('operation_id',p_operation_id,'source',p_source,'id',p_report_id,'status',p_new_status,'reviewed_at',reviewed,'outcome',safe_outcome);
 insert into private.support_review_audit(operation_id,payload,source,report_id,operator_id,private_note,result) values(p_operation_id,payload,p_source,p_report_id,p_operator_id,p_private_note,result);
 return result;
end $$;
revoke all on function private.support_classify_report(),private.support_audit_immutable() from public,anon,authenticated,service_role;
revoke all on function public.support_action(uuid,uuid,text,jsonb),public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public.support_action(uuid,uuid,text,jsonb),public.support_review_report(uuid,text,uuid,text,text,text,text,text,timestamptz) to service_role;
