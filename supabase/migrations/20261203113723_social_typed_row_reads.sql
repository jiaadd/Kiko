-- Fix the five hosted SQLSTATE 42846 record-to-table casts with typed loop rows.
-- Existing functions MUST exist with the expected ACL before replacement. CREATE OR
-- REPLACE retains ownership and ACLs; no new function, grant, table or policy.
-- Queries, projection helpers, locks, live-session checks and cursors are unchanged.
do $acl$
declare signature text;f oid;
begin
 foreach signature in array array['private.social_action_before_deletion(uuid,uuid,text,jsonb)','public.social_action(uuid,uuid,text,jsonb)'] loop
  f:=pg_catalog.to_regprocedure(signature);
  if f is null then raise exception 'social row-read prerequisite missing: %',signature;end if;
  if exists(select 1 from pg_catalog.pg_proc p cross join lateral pg_catalog.aclexplode(coalesce(p.proacl,pg_catalog.acldefault('f',p.proowner))) a where p.oid=f and a.grantee=0 and a.privilege_type='EXECUTE')
   or pg_catalog.has_function_privilege('anon',f,'EXECUTE')
   or pg_catalog.has_function_privilege('authenticated',f,'EXECUTE') then
   raise exception 'social row-read unexpected client execute: %',signature;
  end if;
  if pg_catalog.has_function_privilege('service_role',f,'EXECUTE') is distinct from (signature='public.social_action(uuid,uuid,text,jsonb)') then
   raise exception 'social row-read unexpected service execute: %',signature;
  end if;
 end loop;
end $acl$;

create or replace function private.social_action_before_deletion(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=p_user_id;peer uuid;cid uuid;mid uuid;ident uuid;lim int:=coalesce((p_payload->>'limit')::int,20);ct timestamptz;ci uuid;c public.social_conversations;m public.social_messages;up private.social_uploads;rep private.social_reports;rowdata record;video_row public.short_videos;conversation_row public.social_conversations;message_row public.social_messages;items jsonb:='[]';n int:=0;lt timestamptz;li uuid;txt text;path text;kind text;img text;result jsonb;
begin
 if not private.social_live(u,p_session_id) then raise exception 'invalid_session';end if;
 if lim not between 1 and 20 then raise exception 'invalid_input';end if;
 if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;if ct is null or ci is null then raise exception 'invalid_input';end if;end if;
 peer:=(p_payload->>'author_id')::uuid;cid:=(p_payload->>'conversation_id')::uuid;ident:=(p_payload->>'id')::uuid;
 -- Resolve membership before obtaining pair or any conversation/message row lock.
 if cid is not null then
 select * into c from public.social_conversations where id=cid and u in (low_id,high_id);if not found then raise exception 'unavailable';end if;
 peer:=case when c.low_id=u then c.high_id else c.low_id end;
 end if;
 if p_action='report_message' then
 select * into m from public.social_messages where id=(p_payload->>'message_id')::uuid;
 select * into c from public.social_conversations where id=m.conversation_id and u in (low_id,high_id);
 if c.id is null then raise exception 'unavailable';end if;peer:=case when c.low_id=u then c.high_id else c.low_id end;
 end if;
 if peer is not null then
 perform private.social_pair(u,peer);
 if not private.social_available(peer) and not (p_action='block' and p_payload->>'value'='false' and exists(select 1 from public.user_blocks where user_id=u and author_id=peer)) then raise exception 'unavailable';end if;
 -- Actor state is authoritative here as well, after a possible pair-lock wait.
 if not private.social_live(u,p_session_id) then raise exception 'invalid_session';end if;
 if private.community_blocked(u,peer) and p_action<>'block' then raise exception 'unavailable';end if;
 end if;
 if p_action in ('profile_update','avatar_prepare','avatar_commit','cover_prepare','cover_commit','message_prepare','send_message','report_user','report_message') then
 -- Per-sender quota mutex; no path that holds it subsequently acquires a pair lock.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(u::text,9528));
 end if;
 if not private.social_live(u,p_session_id) then raise exception 'invalid_session';end if;
 if peer is not null and p_action<>'block' and not private.social_available(peer) then raise exception 'unavailable';end if;
 if p_action='profile' then
 if peer is null then raise exception 'invalid_input';end if;return jsonb_build_object('profile',private.social_person(u,peer));
 elsif p_action='profile_update' then
 txt:=btrim(p_payload->>'display_name');img:=btrim(p_payload->>'bio');
 if txt is null or char_length(txt) not between 1 and 40 or txt ~ '[[:cntrl:]]' or img is null or char_length(img)>300 or img ~ '[[:cntrl:]]' then raise exception 'invalid_input';end if;
 update public.profiles set display_name=txt,bio=img where id=u;return jsonb_build_object('profile',private.social_person(u,u));
 elsif p_action in ('follow','block') then
 if peer is null or peer=u or jsonb_typeof(p_payload->'value')<>'boolean' then raise exception 'invalid_input';end if;
 if p_action='follow' then
 if (p_payload->>'value')::boolean then insert into public.user_follows(user_id,author_id) values(u,peer) on conflict do nothing;else delete from public.user_follows where user_id=u and author_id=peer;end if;
 return jsonb_build_object('profile',private.social_person(u,peer));
 else
 if (p_payload->>'value')::boolean then insert into public.user_blocks(user_id,author_id) values(u,peer) on conflict do nothing;else delete from public.user_blocks where user_id=u and author_id=peer;end if;return jsonb_build_object('ok',true);end if;
 elsif p_action='conversation_open' then
 if peer is null or peer=u then raise exception 'invalid_input';end if;
 insert into public.social_conversations(low_id,high_id) values(least(u,peer),greatest(u,peer)) on conflict(low_id,high_id) do nothing;
 select * into c from public.social_conversations where low_id=least(u,peer) and high_id=greatest(u,peer);return jsonb_build_object('conversation',private.social_conversation(u,c));
 elsif p_action in ('avatar_prepare','cover_prepare','message_prepare','avatar_commit','cover_commit','send_message') then
 kind:=case when p_action like 'avatar_%' then 'avatar' when p_action like 'cover_%' then 'cover' else 'message' end;
 txt:=coalesce(p_payload->>'body','');img:=p_payload->>'_image_hash';
 if ident is null or char_length(txt)>2000 or (kind='message' and cid is null) or (kind in ('avatar','cover') and img is null) or (kind='message' and btrim(txt)='' and img is null) then raise exception 'invalid_input';end if;
 if img is not null and img !~ '^[0-9a-f]{64}$' then raise exception 'invalid_input';end if;
 select * into up from private.social_uploads where id=ident;
 if up.id is not null and (up.user_id<>u or up.kind<>kind or up.conversation_id is distinct from cid or up.body<>txt or up.image_hash is distinct from img) then raise exception 'immutable_conflict';end if;
 if kind='message' then
 select * into m from public.social_messages where id=ident;
 if m.id is not null then
 if m.sender_id<>u or m.conversation_id<>cid or m.body<>txt or (m.image_path is not null)<>(img is not null) then raise exception 'immutable_conflict';end if;
 return jsonb_build_object('message',private.social_message(u,m));end if;end if;
 if p_action in ('avatar_prepare','cover_prepare','message_prepare') then
 if img is null then raise exception 'invalid_input';end if;
 if up.id is null then
 if (select count(*) from private.social_uploads where user_id=u and created_at>now()-interval '1 hour')>=60 then raise exception 'rate_limited';end if;
 path:=u::text||'/'||kind||'/'||ident::text||'.jpg';
 insert into private.social_uploads(id,user_id,kind,conversation_id,body,image_hash,path) values(ident,u,kind,cid,txt,img,path) returning * into up;
 end if;return jsonb_build_object('_upload_path',up.path);
 end if;
 if img is not null and (up.id is null or coalesce(p_payload->>'_media_validated','')<>'true') then raise exception 'upload_incomplete';end if;
 if kind='cover' then
 update public.profiles set cover_url='social:'||up.path where id=u;return jsonb_build_object('profile',private.social_person(u,u));end if;
 if kind='avatar' then
 update public.profiles set avatar_url='social:'||up.path where id=u;return jsonb_build_object('profile',private.social_person(u,u));end if;
 if (select count(*) from public.social_messages where sender_id=u and created_at>now()-interval '1 minute')>=30 or (select count(*) from public.social_messages where sender_id=u and created_at>now()-interval '1 day')>=500 then raise exception 'rate_limited';end if;
 insert into public.social_messages(id,conversation_id,sender_id,body,image_path) values(ident,cid,u,txt,up.path) returning * into m;
 return jsonb_build_object('message',private.social_message(u,m));
 elsif p_action='message_read' then
 select * into m from public.social_messages where id=(p_payload->>'message_id')::uuid and conversation_id=cid;if not found then raise exception 'unavailable';end if;
 insert into private.social_reads values(cid,u,m.created_at,m.id) on conflict(conversation_id,user_id) do update set read_time=excluded.read_time,read_id=excluded.read_id where (social_reads.read_time,social_reads.read_id)<(excluded.read_time,excluded.read_id);
 return jsonb_build_object('ok',true);
 elsif p_action in ('report_user','report_message') then
 if ident is null or peer is null or peer=u or p_payload->>'reason' not in ('spam','nudity','violence','harassment','misinformation','other') or char_length(coalesce(p_payload->>'details',''))>1000 then raise exception 'invalid_input';end if;
 mid:=case when p_action='report_message' then m.id else null end;
 select * into rep from private.social_reports where id=ident;
 if rep.id is not null then
 if rep.user_id<>u or rep.author_id<>peer or rep.message_id is distinct from mid or rep.reason<>p_payload->>'reason' or rep.details<>coalesce(p_payload->>'details','') then raise exception 'immutable_conflict';end if;
 else
 if (select count(*) from private.social_reports where user_id=u and created_at>now()-interval '1 day')>=20 then raise exception 'rate_limited';end if;
 insert into private.social_reports(id,user_id,author_id,message_id,reason,details) values(ident,u,peer,mid,p_payload->>'reason',coalesce(p_payload->>'details',''));end if;return jsonb_build_object('ok',true);
 elsif p_action in ('notification_read','notifications_read','notification_delete') then
 if p_action='notification_delete' then delete from public.social_notifications where user_id=u and id=ident;
 else update public.social_notifications set is_read=true where user_id=u and not is_read and (p_action='notifications_read' or id=ident);end if;return jsonb_build_object('ok',true);
 elsif p_action='unread' then
 return jsonb_build_object('messages',(select coalesce(sum((private.social_conversation(u,x)->>'unread_count')::int),0) from public.social_conversations x where u in (low_id,high_id) and private.social_available(low_id) and private.social_available(high_id) and not private.community_blocked(low_id,high_id)),'notifications',(select count(*) from public.social_notifications x where x.user_id=u and not x.is_read and private.social_notification_visible(u,x)));
 elsif p_action='profile_videos' then
 if peer is null then raise exception 'invalid_input';end if;
 for video_row in select v.* from public.short_videos v where v.user_id=peer and v.status='published' and private.community_visible(u,v) and (ct is null or (v.published_at,v.id)<(ct,ci)) order by v.published_at desc,v.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.community_video(u,video_row));lt:=video_row.published_at;li:=video_row.id;end loop;
 elsif p_action in ('followers','following','blocked') then
 if p_action<>'blocked' and peer is null then raise exception 'invalid_input';end if;
 for rowdata in
 select z.person,z.t from (
 select f.user_id person,f.created_at t from public.user_follows f where p_action='followers' and f.author_id=peer and private.social_available(f.user_id) and not private.community_blocked(f.user_id,f.author_id)
 union all select f.author_id,f.created_at from public.user_follows f where p_action='following' and f.user_id=peer and private.social_available(f.author_id) and not private.community_blocked(f.user_id,f.author_id)
 union all select b.author_id,b.created_at from public.user_blocks b where p_action='blocked' and b.user_id=u) z
 where (p_action='blocked' or not private.community_blocked(u,z.person)) and (ct is null or (z.t,z.person)<(ct,ci)) order by z.t desc,z.person desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(case when p_action='blocked' then private.social_blocked_person(u,rowdata.person) else private.social_person(u,rowdata.person) end);lt:=rowdata.t;li:=rowdata.person;end loop;
 elsif p_action='conversations' then
 for conversation_row in select x.* from public.social_conversations x where u in (x.low_id,x.high_id) and private.social_available(x.low_id) and private.social_available(x.high_id) and not private.community_blocked(x.low_id,x.high_id) and (ct is null or (x.updated_at,x.id)<(ct,ci)) order by x.updated_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_conversation(u,conversation_row));lt:=conversation_row.updated_at;li:=conversation_row.id;end loop;
 elsif p_action='messages' then
 if cid is null then raise exception 'invalid_input';end if;
 for message_row in select x.* from public.social_messages x where x.conversation_id=cid and (ct is null or (x.created_at,x.id)<(ct,ci)) order by x.created_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_message(u,message_row));lt:=message_row.created_at;li:=message_row.id;end loop;
 elsif p_action='notifications' then
 if coalesce(p_payload->>'filter','all') not in ('all','likes','system') then raise exception 'invalid_input';end if;
 for rowdata in select x.* from public.social_notifications x where x.user_id=u and private.social_notification_visible(u,x) and (coalesce(p_payload->>'filter','all')='all' or (p_payload->>'filter'='likes' and x.kind='like')) and (ct is null or (x.created_at,x.id)<(ct,ci)) order by x.created_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;
 items:=items||jsonb_build_array(jsonb_build_object('id',rowdata.id,'kind',rowdata.kind,'actor',private.social_person(u,rowdata.actor_id),'video_id',rowdata.video_id,'body',case rowdata.kind when 'follow' then 'Started following you.' when 'like' then 'Liked your video.' else 'Commented on your video.' end,'created_at',rowdata.created_at,'is_read',rowdata.is_read));lt:=rowdata.created_at;li:=rowdata.id;end loop;
 else raise exception 'invalid_action';end if;
 result:=jsonb_build_object('items',items,'next_cursor',case when n>lim then jsonb_build_object('timestamp',lt,'id',li) else null end);
 if p_action='messages' then result:=result||jsonb_build_object('conversation',private.social_conversation(u,c));end if;return result;
end $$;

create or replace function public.social_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.social_conversations;conversation_row public.social_conversations;message_row public.social_messages;items jsonb:='[]';lim int:=coalesce((p_payload->>'limit')::int,20);ct timestamptz;ci uuid;tail jsonb;n int:=0;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload->>'conversation_id' is not null then select * into c from public.social_conversations where id=(p_payload->>'conversation_id')::uuid and p_user_id in (low_id,high_id);end if;
 if c.id is not null and private.account_deletion_readonly(p_user_id,c) and p_action<>'messages' then raise exception 'unavailable';end if;
 if p_action='conversations' or (p_action='messages' and c.id is not null and private.account_deletion_readonly(p_user_id,c)) then
 if lim not between 1 and 20 then raise exception 'invalid_input';end if;
 if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;if ct is null or ci is null then raise exception 'invalid_input';end if;end if;
 if p_action='conversations' then
 for conversation_row in select x.* from public.social_conversations x where p_user_id in (x.low_id,x.high_id) and (private.account_deletion_readonly(p_user_id,x) or (private.social_available(x.low_id) and private.social_available(x.high_id) and not private.community_blocked(x.low_id,x.high_id))) and (ct is null or (x.updated_at,x.id)<(ct,ci)) order by x.updated_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_conversation(p_user_id,conversation_row));tail:=jsonb_build_object('timestamp',conversation_row.updated_at,'id',conversation_row.id);end loop;
 else
 for message_row in select x.* from public.social_messages x where conversation_id=c.id and sender_id=p_user_id and (ct is null or (created_at,id)<(ct,ci)) order by created_at desc,id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_message(p_user_id,message_row));tail:=jsonb_build_object('timestamp',message_row.created_at,'id',message_row.id);end loop;
 end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 return jsonb_build_object('items',items,'next_cursor',case when n>lim then tail else null end)||case when p_action='messages' then jsonb_build_object('conversation',private.social_conversation(p_user_id,c)) else '{}'::jsonb end;
 end if;
 return private.social_action_before_deletion(p_user_id,p_session_id,p_action,p_payload);
end $$;

-- Assert that replacement preserved the service-only public API and closed helper.
do $acl$
declare signature text;f oid;
begin
 foreach signature in array array['private.social_action_before_deletion(uuid,uuid,text,jsonb)','public.social_action(uuid,uuid,text,jsonb)'] loop
  f:=pg_catalog.to_regprocedure(signature);
  if f is null then raise exception 'social row-read prerequisite missing: %',signature;end if;
  if exists(select 1 from pg_catalog.pg_proc p cross join lateral pg_catalog.aclexplode(coalesce(p.proacl,pg_catalog.acldefault('f',p.proowner))) a where p.oid=f and a.grantee=0 and a.privilege_type='EXECUTE')
   or pg_catalog.has_function_privilege('anon',f,'EXECUTE')
   or pg_catalog.has_function_privilege('authenticated',f,'EXECUTE') then
   raise exception 'social row-read unexpected client execute: %',signature;
  end if;
  if pg_catalog.has_function_privilege('service_role',f,'EXECUTE') is distinct from (signature='public.social_action(uuid,uuid,text,jsonb)') then
   raise exception 'social row-read unexpected service execute: %',signature;
  end if;
 end loop;
end $acl$;
