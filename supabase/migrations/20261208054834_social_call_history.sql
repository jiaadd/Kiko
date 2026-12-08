-- Calls share the normal private message, read, reporting and account-deletion lifecycle.
alter table public.social_messages add column call_type text check(call_type in ('voice','video'));
alter table public.social_messages add column call_status text check(call_status in ('calling','canceled','no_answer'));
alter table public.social_messages add column call_ended_at timestamptz;
alter table public.social_messages add constraint social_call_shape check(
 (call_type is null and call_status is null and call_ended_at is null) or
 (call_type is not null and call_status is not null and image_path is null and
  ((call_status='calling' and call_ended_at is null) or (call_status<>'calling' and call_ended_at is not null))));

alter function private.social_message(uuid,public.social_messages) rename to social_message_before_calls;
create function private.social_message(u uuid,m public.social_messages) returns jsonb language plpgsql stable set search_path='' as $$
declare result jsonb; state text; label text;begin
 result:=private.social_message_before_calls(u,m);
 if result is null or m.call_type is null then return result;end if;
 state:=case when m.call_status='calling' and m.created_at<=statement_timestamp()-interval '45 seconds' then 'no_answer' else m.call_status end;
 label:=case when m.call_type='voice' then 'voice' else 'video' end;
 return result||jsonb_build_object('call_type',m.call_type,'call_status',state,'call_ended_at',coalesce(m.call_ended_at,case when state='no_answer' then m.created_at+interval '45 seconds' end),
 'body',case when m.sender_id=u then 'Outgoing '||label||' call · '||case state when 'calling' then 'Calling' when 'canceled' then 'Canceled' else 'No answer' end
 when state='calling' then 'Incoming '||label||' call · Unanswered' else 'Missed '||label||' call' end);
end $$;
revoke all on function private.social_message(uuid,public.social_messages) from public,anon,authenticated,service_role;

alter function public.social_action(uuid,uuid,text,jsonb) set schema private;
alter function private.social_action(uuid,uuid,text,jsonb) rename to social_action_before_calls;
revoke all on function private.social_action_before_calls(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.social_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.social_conversations;m public.social_messages;ident uuid;cid uuid;peer uuid;kind text;label text;r jsonb;begin
 if p_action not in ('call_start','call_finish') then return private.social_action_before_calls(p_user_id,p_session_id,p_action,p_payload);end if;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','id','conversation_id','call_type')) or
 (p_action='call_finish' and p_payload ? 'call_type') then raise exception 'invalid_input';end if;
 ident:=(p_payload->>'id')::uuid;cid:=(p_payload->>'conversation_id')::uuid;kind:=p_payload->>'call_type';
 if ident is null or cid is null or (p_action='call_start' and (kind is null or kind not in ('voice','video'))) then raise exception 'invalid_input';end if;
 select * into c from public.social_conversations where id=cid and p_user_id in (low_id,high_id);
 if c.id is null or c.low_id is null or c.high_id is null then raise exception 'unavailable';end if;
 peer:=case when c.low_id=p_user_id then c.high_id else c.low_id end;
 perform private.social_pair(p_user_id,peer);
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if not private.social_available(peer) or private.community_blocked(p_user_id,peer) then raise exception 'unavailable';end if;
 -- Same pair-then-sender order as send_message. This also serializes retries of one UUID.
 perform 1 from public.profiles where id=p_user_id for update;
 select * into m from public.social_messages where id=ident for update;
 if p_action='call_start' then
  if m.id is not null then
   if m.sender_id<>p_user_id or m.conversation_id<>cid or m.call_type is distinct from kind then raise exception 'immutable_conflict';end if;
  else
   label:=case when kind='voice' then 'Voice call' else 'Video call' end;
   r:=private.social_action_before_calls(p_user_id,p_session_id,'send_message',jsonb_build_object('id',ident,'conversation_id',cid,'body',label));
   update public.social_messages set call_type=kind,call_status='calling' where id=ident returning * into m;
  end if;
 else
  if m.id is null or m.sender_id<>p_user_id or m.conversation_id<>cid or m.call_type is null then raise exception 'unavailable';end if;
  if m.call_status='calling' then
   update public.social_messages set call_status=case when created_at<=clock_timestamp()-interval '45 seconds' then 'no_answer' else 'canceled' end,
    call_ended_at=least(clock_timestamp(),created_at+interval '45 seconds') where id=ident returning * into m;
   perform private.social_hint(p_user_id,'messages');perform private.social_hint(peer,'messages');
  end if;
 end if;
 return jsonb_build_object('message',private.social_message(p_user_id,m));
end $$;
revoke all on function public.social_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.social_action(uuid,uuid,text,jsonb) to service_role;
