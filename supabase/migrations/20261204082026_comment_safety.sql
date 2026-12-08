-- Comment safety extends existing private report identities, status/audit and
-- erasure machinery. No existing report is resolved and no media review is skipped.
alter table private.social_reports add column comment_id uuid references public.video_comments(id) on delete set null;
alter table private.social_reports add column comment_key_hash bytea;
alter table private.social_reports drop constraint support_target_type;
alter table private.social_reports add constraint support_target_type check(target_type in ('user','message','comment'));
alter table private.social_reports add constraint support_comment_target check(
 (target_type='comment' and comment_key_hash is not null and message_id is null)
 or (target_type<>'comment' and comment_id is null and comment_key_hash is null));
create index support_social_comment on private.social_reports(comment_id) where comment_id is not null;
create index support_social_comment_hash on private.social_reports(comment_key_hash) where target_type='comment';

create or replace function private.support_classify_report() returns trigger language plpgsql set search_path='' as $$
declare actual_author uuid;
begin
 if tg_op='INSERT' then
  if new.comment_id is not null then
   select user_id into actual_author from public.video_comments where id=new.comment_id and deleted_at is null;
   if not found or actual_author is distinct from new.author_id or actual_author=new.user_id or new.message_id is not null then raise exception 'comment_unavailable';end if;
   new.target_type:='comment';new.comment_key_hash:=private.account_deletion_hash('comment:'||new.comment_id::text);
  else
   new.target_type:=case when new.message_id is null then 'user' else 'message' end;
   new.comment_key_hash:=null;
  end if;
 elsif new.target_type is distinct from old.target_type then raise exception 'invalid_request';
 elsif old.target_type='comment' and (new.comment_key_hash is distinct from old.comment_key_hash
   or (new.comment_id is not null and new.comment_id is distinct from old.comment_id)
   or (new.author_id is not null and new.author_id is distinct from old.author_id)
   or new.message_id is not null) then raise exception 'report_conflict';
 end if;
 return new;
end $$;

-- Both soft removal and FK/cascade deletion erase the comment pointer. The
-- HMAC binds a retry to its original opaque target without retaining the UUID/body.
-- Keep the private accused binding while its account exists, matching message
-- reports. Existing account erasure uses it to purge private audit notes before
-- its profile FK becomes NULL. Owners never receive this binding.
-- Pending reports stay pending until an explicit trusted decision.
create function private.support_erase_comment_target() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' or (new.deleted_at is not null and old.deleted_at is null) then
  update private.social_reports set comment_id=null
   where target_type='comment' and comment_key_hash=private.account_deletion_hash('comment:'||old.id::text)
    and comment_id is not null;
 end if;
 return null;
end $$;
create trigger support_comment_erasure after update of deleted_at or delete on public.video_comments for each row execute function private.support_erase_comment_target();

-- A bounded, explicit baseline for severe public text. NFKC folds width variants;
-- format separators disappear, punctuation/space between letters is bounded.
-- Token boundaries keep ordinary travel names such as Pornic/Essex/Scunthorpe safe.
create function private.community_public_text_allowed(value text) returns boolean language plpgsql immutable set search_path='' as $$
declare normalized text; phrase text; pattern text;
begin
 if value is null then return true;end if;
 if char_length(value)>500 then return false;end if;
 normalized:=lower(translate(pg_catalog.normalize(value,'NFKC'),U&'\00AD\034F\061C\180E\200B\200C\200D\200E\200F\202A\202B\202C\202D\202E\2060\2061\2062\2063\2064\2066\2067\2068\2069\FEFF',''));
 if char_length(normalized)>4000 then return false;end if;
 foreach phrase in array array['fuck you','fucking idiot','motherfucker','kill yourself','go die',
   'i will kill you','ill kill you','i am going to kill you','i will rape you','ill rape you',
   'porn','pornography','send nudes','suck my dick','nigger','n1gger','faggot','f4ggot','you kike','you chink'] loop
  phrase:=regexp_replace(phrase,'[^a-z0-9]','','g');
  select '(^|[^[:alnum:]])'||string_agg(letter,'[[:space:][:punct:]]{0,3}' order by ordinal)||'($|[^[:alnum:]])'
   into pattern from regexp_split_to_table(phrase,'') with ordinality x(letter,ordinal);
  if normalized ~ pattern then return false;end if;
 end loop;
 return true;
end $$;
create function private.community_public_text_guard() returns trigger language plpgsql set search_path='' as $$
declare content text;
begin
 if tg_table_schema<>'public' or tg_table_name not in ('video_comments','short_videos') then raise exception 'forbidden';end if;
 if tg_table_name='video_comments' then content:=new.body;else content:=new.caption;end if;
 if not private.community_public_text_allowed(content) then raise exception 'content_not_allowed';end if;
 return new;
end $$;
create trigger community_comment_text_guard before insert or update of body on public.video_comments for each row execute function private.community_public_text_guard();
create trigger community_caption_text_guard before insert or update of caption on public.short_videos for each row execute function private.community_public_text_guard();

alter function public.community_action(uuid,uuid,text,jsonb) rename to community_action_before_comment_safety;
alter function public.community_action_before_comment_safety(uuid,uuid,text,jsonb) set schema private;
revoke all on function private.community_action_before_comment_safety(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.community_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.video_comments; v public.short_videos; prior private.social_reports; target uuid; report uuid; reason text; details text; peer uuid;
begin
 if p_action is distinct from 'report_comment' then return private.community_action_before_comment_safety(p_user_id,p_session_id,p_action,p_payload);end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload is null or jsonb_typeof(p_payload)<>'object'
  or exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','comment_id','report_id','reason','details'))
  or jsonb_typeof(p_payload->'comment_id') is distinct from 'string' or jsonb_typeof(p_payload->'report_id') is distinct from 'string'
  or jsonb_typeof(p_payload->'reason') is distinct from 'string'
  or (p_payload->'details' is not null and p_payload->'details'<>'null'::jsonb and jsonb_typeof(p_payload->'details')<>'string') then raise exception 'invalid_input';end if;
 target:=(p_payload->>'comment_id')::uuid;report:=(p_payload->>'report_id')::uuid;
 reason:=p_payload->>'reason';details:=coalesce(p_payload->>'details','');
 if target is null or report is null or reason not in ('spam','nudity','violence','harassment','misinformation','other') or char_length(details)>1000 then raise exception 'invalid_input';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(report::text,6106));
 select * into c from public.video_comments where id=target;
 if not found or c.user_id=p_user_id or c.deleted_at is not null then raise exception 'comment_unavailable';end if;
 select * into v from public.short_videos where id=c.video_id;
 if not found then raise exception 'comment_unavailable';end if;
 -- Canonical pair ordering matches relationship mutations, before target row locks.
 for peer in select x from (select distinct unnest(array[c.user_id,v.user_id]) x) q order by least(p_user_id,x),greatest(p_user_id,x) loop perform private.social_pair(p_user_id,peer);end loop;
 perform 1 from public.profiles where id in(p_user_id,c.user_id,v.user_id) order by id for key share;
 select * into v from public.short_videos where id=c.video_id for share;
 select * into c from public.video_comments where id=target and video_id=v.id for share;
 if not found or c.user_id=p_user_id or c.deleted_at is not null or v.status<>'published'
  or not private.community_visible(p_user_id,v) or not private.social_available(c.user_id)
  or private.community_blocked(p_user_id,c.user_id) then raise exception 'comment_unavailable';end if;
 select * into prior from private.social_reports where id=report for update;
 if found then
  if prior.user_id<>p_user_id or prior.target_type<>'comment' or prior.comment_id is distinct from target
   or prior.comment_key_hash is distinct from private.account_deletion_hash('comment:'||target::text)
   or prior.author_id is distinct from c.user_id or prior.reason<>reason or prior.details<>details then raise exception 'report_conflict';end if;
 else
  if (select count(*) from private.social_reports where user_id=p_user_id and created_at>clock_timestamp()-interval '1 day')>=20 then raise exception 'rate_limited';end if;
  insert into private.social_reports(id,user_id,author_id,comment_id,reason,details,target_type)
   values(report,p_user_id,c.user_id,target,reason,details,'comment');
 end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 return jsonb_build_object('ok',true);
exception when invalid_text_representation then raise exception 'invalid_input';
end $$;
revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;

-- Preserve the public deletion/tombstone wrapper; extend only its guarded body.
create or replace function private.support_review_report_before_deletion(p_operation_id uuid,p_source text,p_report_id uuid,p_expected_status text,p_new_status text,p_action text,p_operator_id text,p_private_note text,p_restriction_until timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare payload jsonb; prior private.support_review_audit; target uuid; video_author uuid; target_video uuid; target_message uuid; target_comment uuid; comment_video uuid; comment_author uuid; parent_author uuid; target_kind text; reporter uuid; current_status text; video public.short_videos; banned timestamptz; result jsonb; safe_outcome text; reviewed timestamptz;
begin
 if p_operation_id is null or p_report_id is null or coalesce(p_source,'') not in ('video','social') or coalesce(p_expected_status,'') not in ('pending','reviewing') or coalesce(p_new_status,'') not in ('reviewing','resolved','dismissed') or coalesce(p_action,'') not in ('none','remove_video','remove_comment','restrict_account') or p_operator_id is null or char_length(btrim(p_operator_id)) not between 1 and 120 or p_private_note is null or char_length(p_private_note)>2000 then raise exception 'invalid_request';end if;
 if (p_expected_status='reviewing' and p_new_status='reviewing') or (p_action<>'none' and p_new_status<>'resolved') or (p_action='remove_video' and p_source<>'video') or (p_action='remove_comment' and p_source<>'social') or (p_action<>'restrict_account' and p_restriction_until is not null) then raise exception 'invalid_transition';end if;
 payload:=jsonb_build_object('source',p_source,'report_id',p_report_id,'expected_status',p_expected_status,'new_status',p_new_status,'action',p_action,'operator_id',p_operator_id,'private_note',p_private_note,'restriction_until',p_restriction_until);
 -- Operation mutex precedes all target/report locks; exact retries never reapply actions.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation_id::text,6096));
 select * into prior from private.support_review_audit where operation_id=p_operation_id;
 if found then if prior.payload<>payload then raise exception 'operation_conflict';end if;return prior.result;end if;
 -- Read the immutable target reference, lock target FIRST, then lock report.
 -- SET NULL deletion updates acquire the same target-before-report order.
 if p_source='video' then
 select video_id,user_id into target,reporter from public.content_reports where id=p_report_id;
 else select author_id,user_id,message_id,target_type,comment_id into target,reporter,target_message,target_kind,target_comment from private.social_reports where id=p_report_id;end if;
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
 elsif p_action='remove_comment' then
 if target_kind<>'comment' or target_comment is null then raise exception 'target_unavailable';end if;
 select c.user_id,c.video_id,v.user_id into comment_author,comment_video,parent_author
  from public.video_comments c join public.short_videos v on v.id=c.video_id where c.id=target_comment;
 if not found or comment_author is distinct from target or comment_author=reporter then raise exception 'target_unavailable';end if;
 -- The comment update emits hints to commenter and parent owner, so both profile
 -- FK locks precede video/comment/report. Match author/parent deletion cascades.
 perform 1 from public.profiles where id in(comment_author,parent_author) order by id for key share;
 perform 1 from public.short_videos where id=comment_video and user_id=parent_author and status='published' for share;
 if not found then raise exception 'target_unavailable';end if;
 perform 1 from public.video_comments where id=target_comment and user_id=comment_author and video_id=comment_video and deleted_at is null for update;
 if not found then raise exception 'target_unavailable';end if;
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
 elsif target_kind='comment' then
 select c.video_id,v.user_id into comment_video,parent_author from public.video_comments c join public.short_videos v on v.id=c.video_id
  where c.id=target_comment and c.user_id=target and c.user_id<>reporter and c.deleted_at is null;
 if not found then raise exception 'target_unavailable';end if;
 perform 1 from public.profiles where id=parent_author for key share;
 if not found then raise exception 'target_unavailable';end if;
 perform 1 from public.short_videos where id=comment_video and user_id=parent_author and status='published' for share;
 if not found then raise exception 'target_unavailable';end if;
 perform 1 from public.video_comments where id=target_comment and video_id=comment_video and user_id=target and user_id<>reporter and deleted_at is null for share;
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
 if p_source='social' and not exists(select 1 from private.social_reports where id=p_report_id and author_id=target and (target_kind='user' or (target_kind='message' and message_id=target_message) or (target_kind='comment' and comment_id=target_comment))) then raise exception 'target_unavailable';end if;
 end if;
 if p_action='remove_comment' and not exists(select 1 from private.social_reports where id=p_report_id and target_type='comment' and comment_id=target_comment and author_id=comment_author) then raise exception 'target_unavailable';end if;
 if p_action='remove_video' then update public.short_videos set status='removed' where id=video.id;
 elsif p_action='remove_comment' then update public.video_comments set deleted_at=clock_timestamp() where id=target_comment;
 elsif p_action='restrict_account' then update auth.users set banned_until=greatest(coalesce(banned,p_restriction_until),p_restriction_until) where id=target;end if;
 reviewed:=case when p_new_status in ('resolved','dismissed') then clock_timestamp() else null end;
 safe_outcome:=case when p_new_status='dismissed' then 'no_violation' when p_action in ('remove_video','remove_comment') then 'content_removed' when p_action='restrict_account' then 'action_taken' when p_new_status='resolved' then 'reviewed' else null end;
 if p_source='video' then update public.content_reports set status=p_new_status,reviewed_at=reviewed,outcome=safe_outcome where id=p_report_id;
 else update private.social_reports set status=p_new_status,reviewed_at=reviewed,outcome=safe_outcome where id=p_report_id;end if;
 result:=jsonb_build_object('operation_id',p_operation_id,'source',p_source,'id',p_report_id,'status',p_new_status,'reviewed_at',reviewed,'outcome',safe_outcome);
 insert into private.support_review_audit(operation_id,payload,source,report_id,operator_id,private_note,result) values(p_operation_id,payload,p_source,p_report_id,p_operator_id,p_private_note,result);
 return result;
end $$;

-- Trusted read surface for operators; never reachable through a public Edge action.
-- Ordinary support_action continues its exact owner-safe projection and cursors.
create function private.support_operator_report(p_source text,p_id uuid) returns jsonb language plpgsql stable set search_path='' as $$
declare result jsonb; target jsonb; r private.social_reports; v public.short_videos; c public.video_comments; m public.social_messages;
begin
 select to_jsonb(x)-'user_id' into result from private.support_owner_reports x where source=p_source and id=p_id;
 if result is null then return null;end if;
 if p_source='video' then
  select sv.* into v from public.content_reports cr join public.short_videos sv on sv.id=cr.video_id where cr.id=p_id;
  if found and v.status='published' and v.reservation_state='committed' then target:=jsonb_build_object('available',true,'video_id',v.id,'author_id',v.user_id,'caption',v.caption);end if;
 else
  select * into r from private.social_reports where id=p_id;
  if r.target_type='comment' then
   select vc.* into c from public.video_comments vc join public.short_videos sv on sv.id=vc.video_id
    where vc.id=r.comment_id and vc.user_id=r.author_id and vc.deleted_at is null and sv.status='published';
   if found then target:=jsonb_build_object('available',true,'comment_id',c.id,'video_id',c.video_id,'author_id',c.user_id,'body',c.body);end if;
  elsif r.target_type='message' then
   select * into m from public.social_messages where id=r.message_id and sender_id=r.author_id;
   if found then target:=jsonb_build_object('available',true,'message_id',m.id,'author_id',m.sender_id,'body',m.body);end if;
  elsif r.author_id is not null and exists(select 1 from public.profiles where id=r.author_id) then target:=jsonb_build_object('available',true,'author_id',r.author_id);end if;
 end if;
 return result||jsonb_build_object('target',coalesce(target,jsonb_build_object('available',false)));
end $$;
create function public.support_operator_reports(p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; items jsonb:='[]'; r record; lim int; status_filter text; c jsonb; tail jsonb; more boolean:=false; n int:=0;
begin
 if p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'invalid_request';end if;
 if p_action='report' then
  if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('id','source')) or coalesce(p_payload->>'source','') not in ('video','social') or p_payload->>'id' is null then raise exception 'invalid_request';end if;
  result:=private.support_operator_report(p_payload->>'source',(p_payload->>'id')::uuid);
  if result is null then raise exception 'not_found';end if;return jsonb_build_object('report',result);
 elsif p_action='reports' then
  if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('status','limit','cursor')) then raise exception 'invalid_request';end if;
  lim:=coalesce((p_payload->>'limit')::int,20);status_filter:=coalesce(p_payload->>'status','pending');c:=nullif(p_payload->'cursor','null'::jsonb);
  if lim not between 1 and 20 or status_filter not in ('pending','reviewing') then raise exception 'invalid_request';end if;
  if c is not null and (jsonb_typeof(c)<>'object' or c->>'timestamp' is null or c->>'id' is null or coalesce(c->>'source','') not in ('video','social') or exists(select 1 from jsonb_object_keys(c) k where k not in ('timestamp','id','source'))) then raise exception 'invalid_request';end if;
  for r in select x.* from private.support_owner_reports x where status=status_filter
    and (c is null or (created_at,id,source)<((c->>'timestamp')::timestamptz,(c->>'id')::uuid,c->>'source'))
    order by created_at desc,id desc,source desc limit lim+1 loop
   n:=n+1;if n>lim then more:=true;exit;end if;
   items:=items||jsonb_build_array(private.support_operator_report(r.source,r.id));tail:=jsonb_build_object('timestamp',r.created_at,'id',r.id,'source',r.source);
  end loop;
  return jsonb_build_object('items',items,'next_cursor',case when more then tail else null end);
 end if;
 raise exception 'invalid_request';
exception when invalid_text_representation or numeric_value_out_of_range or datetime_field_overflow or invalid_datetime_format then raise exception 'invalid_request';
end $$;
revoke all on function private.support_erase_comment_target(),private.community_public_text_allowed(text),private.community_public_text_guard(),private.support_operator_report(text,uuid),private.support_review_report_before_deletion(uuid,text,uuid,text,text,text,text,text,timestamptz) from public,anon,authenticated,service_role;
revoke all on function public.support_operator_reports(text,jsonb) from public,anon,authenticated;
grant execute on function public.support_operator_reports(text,jsonb) to service_role;

-- Preserve FAQ IDs/order and every unrelated entry (including current AI copy).
update private.support_settings set faqs=(
 select jsonb_agg(case when item->>'id'='reports' then jsonb_set(item,'{body}',to_jsonb('Open My Reports to see your post, comment, user and message reports. Pending and reviewing reports await review. Resolved or dismissed reports show a safe outcome without private moderation details.'::text)) else item end order by ordinal)
 from jsonb_array_elements(faqs) with ordinality x(item,ordinal)
) where singleton;
