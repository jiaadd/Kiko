-- Owner-only friend labels and visible News batch reads. No client table/RPC grants.
-- Lock order: existing social pair mutex -> live-state recheck -> remark row.
create table private.friend_remarks(
 owner_id uuid not null references public.profiles(id) on delete cascade,
 friend_id uuid not null references public.profiles(id) on delete cascade,
 remark text not null check(char_length(remark) between 1 and 40 and remark !~ '[[:cntrl:]]' and remark !~ ('['||chr(127)||'-'||chr(159)||']')),
 primary key(owner_id,friend_id),check(owner_id<>friend_id)
);
alter table private.friend_remarks enable row level security;
revoke all on private.friend_remarks from public,anon,authenticated,service_role;
create index friend_remarks_target on private.friend_remarks(friend_id);

create function private.social_friend(viewer uuid,person uuid) returns boolean language sql stable set search_path='' as $$
 select viewer<>person and private.social_available(viewer) and private.social_available(person)
 and not private.community_blocked(viewer,person)
 and exists(select 1 from public.user_follows where user_id=viewer and author_id=person)
 and exists(select 1 from public.user_follows where user_id=person and author_id=viewer);
$$;
revoke all on function private.social_friend(uuid,uuid) from public,anon,authenticated,service_role;

-- Preserve the public identity projection; only the requesting viewer's private row is added.
alter function private.social_person(uuid,uuid) rename to social_person_before_friend_remarks;
revoke all on function private.social_person_before_friend_remarks(uuid,uuid) from public,anon,authenticated,service_role;
create function private.social_person(viewer uuid,person uuid) returns jsonb language sql stable set search_path='' as $$
 select private.social_person_before_friend_remarks(viewer,person)||jsonb_build_object(
 'is_friend',private.social_friend(viewer,person),
 'remark',(select r.remark from private.friend_remarks r where r.owner_id=viewer and r.friend_id=person and private.social_friend(viewer,person)));
$$;
revoke all on function private.social_person(uuid,uuid) from public,anon,authenticated,service_role;
alter function private.social_blocked_person(uuid,uuid) rename to social_blocked_person_before_friend_remarks;
revoke all on function private.social_blocked_person_before_friend_remarks(uuid,uuid) from public,anon,authenticated,service_role;
create function private.social_blocked_person(viewer uuid,person uuid) returns jsonb language sql stable set search_path='' as $$
 select private.social_blocked_person_before_friend_remarks(viewer,person)||jsonb_build_object('is_friend',false,'remark',null);
$$;
revoke all on function private.social_blocked_person(uuid,uuid) from public,anon,authenticated,service_role;

-- Either side leaving the friendship clears both owners' labels; refollow never restores them.
-- The existing BEFORE relationship trigger has already acquired this same pair mutex.
create function private.social_clear_friend_remarks() returns trigger language plpgsql set search_path='' as $$
begin
 delete from private.friend_remarks where (owner_id=old.user_id and friend_id=old.author_id) or (owner_id=old.author_id and friend_id=old.user_id);
 return null;
end $$;
revoke all on function private.social_clear_friend_remarks() from public,anon,authenticated,service_role;
create trigger social_unfollow_clear_remarks after delete on public.user_follows for each row execute function private.social_clear_friend_remarks();

-- Keep new/deleted notification hints. One UPDATE batch emits one hint per recipient.
drop trigger social_notification_hint on public.social_notifications;
create trigger social_notification_hint after insert or delete on public.social_notifications for each row execute function private.social_notification_event();
create function private.social_notification_update_event() returns trigger language plpgsql set search_path='' as $$
declare recipient uuid;
begin
 for recipient in select distinct n.user_id from new_notifications n join old_notifications o using(id) where n.is_read is distinct from o.is_read loop
  perform private.social_hint(recipient,'notifications');
 end loop;
 return null;
end $$;
revoke all on function private.social_notification_update_event() from public,anon,authenticated,service_role;
create trigger social_notification_update_hint after update on public.social_notifications referencing old table as old_notifications new table as new_notifications for each statement execute function private.social_notification_update_event();

-- Extend the live-session entry point while preserving all existing deletion/history behavior.
alter function public.social_action(uuid,uuid,text,jsonb) set schema private;
alter function private.social_action(uuid,uuid,text,jsonb) rename to social_action_before_friend_remarks;
revoke all on function private.social_action_before_friend_remarks(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.social_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare peer uuid;txt text;lim integer;ct timestamptz;ci uuid;r record;items jsonb:='[]';tail jsonb;n integer:=0;changed integer;
begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_action='friend_remark_update' then
  if jsonb_typeof(p_payload) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','author_id','remark')) then raise exception 'invalid_input';end if;
  peer:=(p_payload->>'author_id')::uuid;
  if peer is null or peer=p_user_id or jsonb_typeof(p_payload->'remark') is distinct from 'string' then raise exception 'invalid_input';end if;
  txt:=btrim(p_payload->>'remark');
  if char_length(p_payload->>'remark')>40 or txt ~ '[[:cntrl:]]' or txt ~ ('['||chr(127)||'-'||chr(159)||']') then raise exception 'invalid_input';end if;
  perform private.social_pair(p_user_id,peer);
  if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
  if not private.social_available(peer) or private.community_blocked(p_user_id,peer) then raise exception 'unavailable';end if;
  if not private.social_friend(p_user_id,peer) then raise exception 'forbidden';end if;
  if txt='' then
   delete from private.friend_remarks where owner_id=p_user_id and friend_id=peer;
  else
   insert into private.friend_remarks(owner_id,friend_id,remark) values(p_user_id,peer,txt)
   on conflict(owner_id,friend_id) do update set remark=excluded.remark where friend_remarks.remark is distinct from excluded.remark;
  end if;
  get diagnostics changed=row_count;
  if changed>0 then perform private.social_hint(p_user_id,'social');end if;
  return jsonb_build_object('profile',private.social_person(p_user_id,peer));
 elsif p_action='friends' then
  if jsonb_typeof(p_payload) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','limit','cursor')) then raise exception 'invalid_input';end if;
  lim:=coalesce((p_payload->>'limit')::integer,20);
  if lim not between 1 and 20 then raise exception 'invalid_input';end if;
  if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then
   ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;
   if ct is null or ci is null then raise exception 'invalid_input';end if;
  end if;
  for r in
   select f.author_id person,greatest(f.created_at,back.created_at) t from public.user_follows f
   join public.user_follows back on back.user_id=f.author_id and back.author_id=f.user_id
   where f.user_id=p_user_id and private.social_friend(p_user_id,f.author_id)
   and (ct is null or (greatest(f.created_at,back.created_at),f.author_id)<(ct,ci))
   order by greatest(f.created_at,back.created_at) desc,f.author_id desc limit lim+1
  loop
   n:=n+1;if n>lim then exit;end if;
   items:=items||jsonb_build_array(private.social_person(p_user_id,r.person));tail:=jsonb_build_object('timestamp',r.t,'id',r.person);
  end loop;
  if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
  return jsonb_build_object('items',items,'next_cursor',case when n>lim then tail else null end);
 elsif p_action='notifications_read' then
  if jsonb_typeof(p_payload) is distinct from 'object' or exists(select 1 from jsonb_object_keys(p_payload) k where k<>'action') then raise exception 'invalid_input';end if;
  update public.social_notifications set is_read=true where user_id=p_user_id and not is_read;
  get diagnostics changed=row_count;
  return jsonb_build_object('ok',true,'updated_count',changed);
 end if;
 return private.social_action_before_friend_remarks(p_user_id,p_session_id,p_action,p_payload);
end $$;
revoke all on function public.social_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.social_action(uuid,uuid,text,jsonb) to service_role;
