-- Service-only social API. Pair lock precedes wallet/video/relationship/message row locks.
alter table public.profiles add column bio text not null default '' check(char_length(bio)<=300 and bio !~ '[[:cntrl:]]');
alter table public.profiles add column cover_url text check(cover_url is null or (char_length(cover_url)<=2048 and cover_url like 'social:%'));
revoke update(avatar_url,cover_url) on public.profiles from authenticated;
alter table public.user_follows add column created_at timestamptz not null default now();
alter table public.user_blocks add column created_at timestamptz not null default now();
create index follows_page on public.user_follows(user_id,created_at desc,author_id desc);
create index followers_page on public.user_follows(author_id,created_at desc,user_id desc);
create index blocks_page on public.user_blocks(user_id,created_at desc,author_id desc);
create table public.social_conversations(id uuid primary key default gen_random_uuid(),low_id uuid not null references public.profiles on delete cascade,high_id uuid not null references public.profiles on delete cascade,updated_at timestamptz not null default now(),check(low_id<high_id),unique(low_id,high_id));
create index conversations_low on public.social_conversations(low_id,updated_at desc,id desc);
create index conversations_high on public.social_conversations(high_id,updated_at desc,id desc);
create table public.social_messages(id uuid primary key,conversation_id uuid not null references public.social_conversations on delete cascade,sender_id uuid not null references public.profiles on delete cascade,body text not null check(char_length(body)<=2000),image_path text,created_at timestamptz not null default clock_timestamp());
create index messages_page on public.social_messages(conversation_id,created_at desc,id desc);
create index messages_sender_rate on public.social_messages(sender_id,created_at desc);
create table private.social_reads(conversation_id uuid references public.social_conversations on delete cascade,user_id uuid references public.profiles on delete cascade,read_time timestamptz not null,read_id uuid not null,primary key(conversation_id,user_id));
-- Reservation survives lost replies and binds image bytes AND body before any Storage request.
create table private.social_uploads(id uuid primary key,user_id uuid not null references public.profiles on delete cascade,kind text not null check(kind in ('avatar','cover','message')),conversation_id uuid references public.social_conversations on delete cascade,body text not null,image_hash text not null check(image_hash ~ '^[0-9a-f]{64}$'),path text not null unique,created_at timestamptz not null default now());
create index uploads_rate on private.social_uploads(user_id,created_at);
create table public.social_notifications(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles on delete cascade,actor_id uuid not null references public.profiles on delete cascade,kind text not null check(kind in ('follow','like','comment')),video_id uuid references public.short_videos on delete cascade,source_id uuid,created_at timestamptz not null default clock_timestamp(),is_read boolean not null default false);
create unique index notification_source_once on public.social_notifications(user_id,actor_id,kind,video_id,source_id) nulls not distinct;
create index notifications_page on public.social_notifications(user_id,created_at desc,id desc);
create table private.social_reports(id uuid primary key,user_id uuid not null references public.profiles on delete cascade,author_id uuid references public.profiles on delete cascade,message_id uuid references public.social_messages on delete cascade,reason text not null check(reason in ('spam','nudity','violence','harassment','misinformation','other')),details text not null check(char_length(details)<=1000),created_at timestamptz not null default now());
create index social_reports_rate on private.social_reports(user_id,created_at);
create table public.social_events(id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles on delete cascade,kind text not null check(kind in ('messages','notifications','social','community','wallet','profile')),created_at timestamptz not null default clock_timestamp());
create index events_recipient on public.social_events(user_id,created_at desc,id desc);
do $$ declare t text; begin
 foreach t in array array['social_conversations','social_messages','social_notifications','social_events'] loop
 execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant all on public.%I to service_role',t);end loop;
 foreach t in array array['social_reads','social_uploads','social_reports'] loop execute format('alter table private.%I enable row level security',t);execute format('revoke all on private.%I from public,anon,authenticated',t);end loop;
end $$;
-- Auth soft-deleted, hard-deleted and banned accounts are unavailable to every social surface.
create function private.social_available(u uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from auth.users a join public.profiles p on p.id=a.id where a.id=u and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()));
$$;
create or replace function private.community_visible(a uuid,v public.short_videos) returns boolean language sql stable set search_path='' as $$
 select private.social_available(a) and private.social_available(v.user_id) and (v.status='published' or (v.user_id=a and v.status in ('draft','pending','rejected','failed'))) and not private.community_blocked(a,v.user_id);
$$;
create function private.social_live(u uuid,s uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from auth.users a join auth.sessions b on b.user_id=a.id where a.id=u and private.social_available(u) and b.id=s and (b.not_after is null or b.not_after>now()) and (a.banned_until is null or a.banned_until<=now()));
$$;
-- This sole policy helper receives no caller-selected identity.
create function public.social_event_session() returns boolean language sql stable security definer set search_path='' as $$ select private.social_live(auth.uid(),(auth.jwt()->>'session_id')::uuid); $$;
revoke all on function public.social_event_session() from public,anon;
grant execute on function public.social_event_session() to authenticated;
grant select on public.social_events to authenticated;
create policy events_recipient_live on public.social_events for select to authenticated using(user_id=(select auth.uid()) and (select public.social_event_session()));
alter publication supabase_realtime add table public.social_events;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('kiko-social','kiko-social',false,1048576,array['image/jpeg']);
create function private.social_pair(a uuid,b uuid) returns void language sql set search_path='' as $$ select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(least(a,b)::text||':'||greatest(a,b)::text,7321)); $$;
create function private.social_hint(u uuid,k text) returns void language plpgsql set search_path='' as $$ begin
 if u is null then return;end if;
 -- A cascade may have already removed its recipient. Hints must never block account deletion.
 begin
 insert into public.social_events(user_id,kind) select u,k where exists(select 1 from public.profiles where id=u);
 exception when foreign_key_violation then return; -- concurrent parent removal, noncritical hint only
 end;
 -- Lazy bounded recipient history, no scheduled job. SKIP LOCKED avoids cross-recipient wait cycles.
 delete from public.social_events where id in (select id from public.social_events where user_id=u order by created_at desc,id desc offset 200 limit 200 for update skip locked);
end $$;
create function private.social_person(viewer uuid,person uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',p.id,'display_name',p.display_name,'avatar_url',case when p.avatar_url like 'https://%' then p.avatar_url else null end,'_avatar_path',case when p.avatar_url like 'social:%' then substr(p.avatar_url,8) else null end,'cover_url',null,'_profile_cover_path',case when p.cover_url like 'social:%' then substr(p.cover_url,8) else null end,'bio',p.bio,'follower_count',(select count(*) from public.user_follows f where f.author_id=p.id and private.social_available(f.user_id) and not private.community_blocked(f.user_id,f.author_id)),'following_count',(select count(*) from public.user_follows f where f.user_id=p.id and private.social_available(f.author_id) and not private.community_blocked(f.user_id,f.author_id)),'friend_count',(select count(*) from public.user_follows f where f.user_id=p.id and private.social_available(f.author_id) and not private.community_blocked(p.id,f.author_id) and exists(select 1 from public.user_follows r where r.user_id=f.author_id and r.author_id=p.id)),'is_following',exists(select 1 from public.user_follows f where f.user_id=viewer and f.author_id=p.id and private.social_available(viewer) and not private.community_blocked(viewer,p.id)),'is_self',viewer=p.id) from public.profiles p where p.id=person and private.social_available(viewer) and private.social_available(person) and not private.community_blocked(viewer,person);
$$;
-- Block management exposes only the caller's own target ID and a minimal label, never content.
create function private.social_blocked_person(viewer uuid,person uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',p.id,'display_name',case when private.social_available(person) then p.display_name else 'Unavailable account' end,'avatar_url',null,'cover_url',null,'bio','','follower_count',0,'following_count',0,'friend_count',0,'is_following',false,'is_self',false)
 from public.profiles p where p.id=person and exists(select 1 from public.user_blocks b where b.user_id=viewer and b.author_id=person);
$$;
create or replace function private.community_author(a uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',id,'display_name',display_name,'avatar_url',case when avatar_url like 'https://%' then avatar_url else null end,'_avatar_path',case when avatar_url like 'social:%' then substr(avatar_url,8) else null end) from public.profiles where id=a and private.social_available(a);
$$;
create function private.social_message(u uuid,m public.social_messages) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',m.id,'conversation_id',m.conversation_id,'sender_id',m.sender_id,'body',m.body,'image_url',null,'_image_path',m.image_path,'created_at',m.created_at,'is_owner',m.sender_id=u,'read_by_peer',exists(select 1 from private.social_reads r where r.conversation_id=m.conversation_id and r.user_id<>m.sender_id and (r.read_time,r.read_id)>=(m.created_at,m.id))) where exists(select 1 from public.social_conversations c where c.id=m.conversation_id and u in (c.low_id,c.high_id) and private.social_available(c.low_id) and private.social_available(c.high_id) and not private.community_blocked(c.low_id,c.high_id));
$$;
create function private.social_conversation(u uuid,c public.social_conversations) returns jsonb language sql stable set search_path='' as $$
 select case when u not in (c.low_id,c.high_id) or not private.social_available(c.low_id) or not private.social_available(c.high_id) or private.community_blocked(c.low_id,c.high_id) then jsonb_build_object('id',c.id,'peer',null,'available',false,'last_message',null,'unread_count',0,'updated_at',c.updated_at) else
 jsonb_build_object('id',c.id,'peer',private.social_person(u,case when c.low_id=u then c.high_id else c.low_id end),'available',true,'last_message',(select private.social_message(u,m) from public.social_messages m where m.conversation_id=c.id order by created_at desc,id desc limit 1),'unread_count',(select count(*) from public.social_messages m where m.conversation_id=c.id and m.sender_id<>u and not exists(select 1 from private.social_reads r where r.conversation_id=c.id and r.user_id=u and (r.read_time,r.read_id)>=(m.created_at,m.id))),'updated_at',c.updated_at) end;
$$;
create function private.social_notification_visible(u uuid,n public.social_notifications) returns boolean language sql stable set search_path='' as $$
 select n.user_id=u and private.social_available(u) and private.social_available(n.actor_id) and not private.community_blocked(u,n.actor_id) and (n.video_id is null or exists(select 1 from public.short_videos v where v.id=n.video_id and v.status='published' and private.community_visible(u,v))) and
 (n.kind<>'follow' or exists(select 1 from public.user_follows where user_id=n.actor_id and author_id=u)) and
 (n.kind<>'like' or exists(select 1 from public.video_likes where user_id=n.actor_id and video_id=n.video_id)) and
 (n.kind<>'comment' or exists(select 1 from public.video_comments where id=n.source_id and deleted_at is null));
$$;
-- Locks for the legacy entry point precede its wallet/video locks, including DELETE.
alter function public.community_action(uuid,uuid,text,jsonb) rename to community_action_legacy;
alter function public.community_action_legacy(uuid,uuid,text,jsonb) set schema private;
create function public.community_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare peer uuid;result jsonb;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_action in ('follow','block') then peer:=(p_payload->>'author_id')::uuid;
 elsif p_action in ('like','create_comment') then select user_id into peer from public.short_videos where id=(p_payload->>'id')::uuid;
 elsif p_action='delete_comment' then select v.user_id into peer from public.video_comments c join public.short_videos v on v.id=c.video_id where c.id=(p_payload->>'comment_id')::uuid;end if;
 if peer is not null then
 perform private.social_pair(p_user_id,peer);
 if not private.social_available(peer) and not (p_action='block' and p_payload->>'value'='false') then raise exception 'video_unavailable';end if;
 end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 result:=private.community_action_legacy(p_user_id,p_session_id,p_action,p_payload);
 -- Older comment paging predates target-account checks; suppress unavailable commenters' content.
 if p_action='comments' then
 result:=jsonb_set(result,'{items}',coalesce((select jsonb_agg(item order by ordinal) from jsonb_array_elements(result->'items') with ordinality x(item,ordinal) where private.social_available((item->'author'->>'id')::uuid)),'[]'::jsonb));
 end if;return result;
end $$;
revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;
revoke all on function private.community_action_legacy(uuid,uuid,text,jsonb) from service_role;
create function private.social_relationship_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then perform private.social_pair(old.user_id,old.author_id);return old;end if;
 perform private.social_pair(new.user_id,new.author_id);
 if tg_table_name='user_follows' and (not private.social_available(new.user_id) or not private.social_available(new.author_id) or private.community_blocked(new.user_id,new.author_id)) then raise exception 'forbidden';end if;
 return new;
end $$;
create trigger social_follow_guard before insert or delete on public.user_follows for each row execute function private.social_relationship_guard();
create trigger social_block_guard before insert or delete on public.user_blocks for each row execute function private.social_relationship_guard();
create function private.social_relationship_event() returns trigger language plpgsql set search_path='' as $$
declare a uuid;b uuid;begin
 if tg_op='DELETE' then a:=old.user_id;b:=old.author_id;else a:=new.user_id;b:=new.author_id;end if;
 if tg_table_name='user_blocks' and tg_op='INSERT' then delete from public.user_follows where (user_id=a and author_id=b) or (user_id=b and author_id=a);end if;
 if tg_table_name='user_follows' and tg_op='INSERT' then insert into public.social_notifications(user_id,actor_id,kind) values(b,a,'follow') on conflict do nothing;end if;
 perform private.social_hint(a,'social');perform private.social_hint(b,'social');return null;
end $$;
create trigger social_follow_event after insert or delete on public.user_follows for each row execute function private.social_relationship_event();
create trigger social_block_event after insert or delete on public.user_blocks for each row execute function private.social_relationship_event();
create function private.social_community_event() returns trigger language plpgsql set search_path='' as $$
declare a uuid;b uuid;v uuid;begin
 if tg_table_name='profiles' then perform private.social_hint(new.id,'profile');return null;
 elsif tg_table_name='wallets' then perform private.social_hint(new.user_id,'wallet');return null;
 elsif tg_table_name='short_videos' then perform private.social_hint(new.user_id,'community');return null;end if;
 if tg_op='DELETE' then a:=old.user_id;v:=old.video_id;else a:=new.user_id;v:=new.video_id;end if;
 select user_id into b from public.short_videos where id=v;
 if tg_op='INSERT' and a<>b and private.social_available(a) and private.social_available(b) and not private.community_blocked(a,b) then
 insert into public.social_notifications(user_id,actor_id,kind,video_id,source_id) values(b,a,case when tg_table_name='video_likes' then 'like' else 'comment' end,v,case when tg_table_name='video_comments' then (to_jsonb(new)->>'id')::uuid else null end) on conflict do nothing;end if;
 perform private.social_hint(a,'community');perform private.social_hint(b,'notifications');return null;
end $$;
-- Account's authenticated owner UPDATE retains its original column grant; only this trigger elevates.
create function private.social_profile_event() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_schema<>'public' or tg_table_name<>'profiles' or tg_op<>'UPDATE' then raise exception 'forbidden';end if;
 perform private.social_hint(new.id,'profile');return null;
end $$;
revoke all on function private.social_profile_event() from public,anon,authenticated;
create trigger social_profile_hint after update on public.profiles for each row execute function private.social_profile_event();
create trigger social_wallet_hint after insert or update on private.wallets for each row execute function private.social_community_event();
create trigger social_video_hint after update on public.short_videos for each row execute function private.social_community_event();
create trigger social_like_hint after insert or delete on public.video_likes for each row execute function private.social_community_event();
create trigger social_comment_hint after insert or update or delete on public.video_comments for each row execute function private.social_community_event();
create function private.social_notification_event() returns trigger language plpgsql set search_path='' as $$ begin
 if tg_op='DELETE' then perform private.social_hint(old.user_id,'notifications');else perform private.social_hint(new.user_id,'notifications');end if;return null;end $$;
create trigger social_notification_hint after insert or update or delete on public.social_notifications for each row execute function private.social_notification_event();
create function public.social_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=p_user_id;peer uuid;cid uuid;mid uuid;ident uuid;lim int:=coalesce((p_payload->>'limit')::int,20);ct timestamptz;ci uuid;c public.social_conversations;m public.social_messages;up private.social_uploads;rep private.social_reports;rowdata record;items jsonb:='[]';n int:=0;lt timestamptz;li uuid;txt text;path text;kind text;img text;result jsonb;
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
 for rowdata in select v.* from public.short_videos v where v.user_id=peer and v.status='published' and private.community_visible(u,v) and (ct is null or (v.published_at,v.id)<(ct,ci)) order by v.published_at desc,v.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.community_video(u,rowdata::public.short_videos));lt:=rowdata.published_at;li:=rowdata.id;end loop;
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
 for rowdata in select x.* from public.social_conversations x where u in (x.low_id,x.high_id) and private.social_available(x.low_id) and private.social_available(x.high_id) and not private.community_blocked(x.low_id,x.high_id) and (ct is null or (x.updated_at,x.id)<(ct,ci)) order by x.updated_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_conversation(u,rowdata::public.social_conversations));lt:=rowdata.updated_at;li:=rowdata.id;end loop;
 elsif p_action='messages' then
 if cid is null then raise exception 'invalid_input';end if;
 for rowdata in select x.* from public.social_messages x where x.conversation_id=cid and (ct is null or (x.created_at,x.id)<(ct,ci)) order by x.created_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.social_message(u,rowdata::public.social_messages));lt:=rowdata.created_at;li:=rowdata.id;end loop;
 elsif p_action='notifications' then
 if coalesce(p_payload->>'filter','all') not in ('all','likes','system') then raise exception 'invalid_input';end if;
 for rowdata in select x.* from public.social_notifications x where x.user_id=u and private.social_notification_visible(u,x) and (coalesce(p_payload->>'filter','all')='all' or (p_payload->>'filter'='likes' and x.kind='like')) and (ct is null or (x.created_at,x.id)<(ct,ci)) order by x.created_at desc,x.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;
 items:=items||jsonb_build_array(jsonb_build_object('id',rowdata.id,'kind',rowdata.kind,'actor',private.social_person(u,rowdata.actor_id),'video_id',rowdata.video_id,'body',case rowdata.kind when 'follow' then 'Started following you.' when 'like' then 'Liked your video.' else 'Commented on your video.' end,'created_at',rowdata.created_at,'is_read',rowdata.is_read));lt:=rowdata.created_at;li:=rowdata.id;end loop;
 else raise exception 'invalid_action';end if;
 result:=jsonb_build_object('items',items,'next_cursor',case when n>lim then jsonb_build_object('timestamp',lt,'id',li) else null end);
 if p_action='messages' then result:=result||jsonb_build_object('conversation',private.social_conversation(u,c));end if;return result;
end $$;
revoke all on function public.social_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.social_action(uuid,uuid,text,jsonb) to service_role;
revoke all on all functions in schema private from public,anon,authenticated;

-- Actual row changes alone emit message/read hints; unchanged monotonic reads do not fire.
create function private.social_message_event() returns trigger language plpgsql set search_path='' as $$
declare c public.social_conversations;begin
 select * into c from public.social_conversations where id=new.conversation_id;
 if tg_table_name='social_messages' then update public.social_conversations set updated_at=(to_jsonb(new)->>'created_at')::timestamptz where id=c.id;end if;
 perform private.social_hint(c.low_id,'messages');perform private.social_hint(c.high_id,'messages');return null;
end $$;
create trigger social_message_hint after insert on public.social_messages for each row execute function private.social_message_event();
create trigger social_read_hint after insert or update on private.social_reads for each row execute function private.social_message_event();
revoke all on all functions in schema private from public,anon,authenticated;
