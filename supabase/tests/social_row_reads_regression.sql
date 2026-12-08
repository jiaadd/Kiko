-- SOURCE ONLY / UNEXECUTED. Root supplies EXISTING authorized QA identities/session
-- and content through the actual API, never fake Auth rows or SQL business DML.
-- Run only selected approved cases; no credentials are printed. All settings below
-- are transaction-local harness inputs, not committed fixture values:
-- kiko.rows.actor, session, author, active_conversation, readonly_conversation,
-- blocked_conversation. Actor must be live, author visible with >=1 published video.
-- Active and readonly conversations require >=2 messages (readonly: actor-owned).
-- Blocked conversation has both participants present and an existing block.
-- The five table-driven cases cover all five changed loop sites. Private direct
-- invocation is privileged test-only coverage of the normally bypassed base list.
begin;
do $test$
declare
 a uuid:=current_setting('kiko.rows.actor')::uuid;
 s uuid:=current_setting('kiko.rows.session')::uuid;
 author uuid:=current_setting('kiko.rows.author')::uuid;
 active_c uuid:=current_setting('kiko.rows.active_conversation')::uuid;
 readonly_c uuid:=current_setting('kiko.rows.readonly_conversation')::uuid;
 c public.social_conversations;spec text;action text;payload jsonb;
 expected jsonb;page jsonb;page2 jsonb;cursor jsonb;first_time timestamptz;
 first_id uuid;rejected boolean;bad_s uuid:=gen_random_uuid();
begin
 if not private.social_live(a,s) then raise exception 'fixture: actor not live';end if;
 select * into c from public.social_conversations where id=active_c;
 if c.id is null or a not in(c.low_id,c.high_id) or not private.social_available(c.low_id) or not private.social_available(c.high_id) or private.community_blocked(c.low_id,c.high_id) then raise exception 'fixture: active conversation not visible';end if;
 select * into c from public.social_conversations where id=readonly_c;
 if c.id is null or not private.account_deletion_readonly(a,c) then raise exception 'fixture: no deleted-peer readonly conversation';end if;
 foreach spec in array array['profile_videos','conversations','base_conversations','messages','readonly_messages'] loop
  action:=case spec when 'base_conversations' then 'conversations' when 'readonly_messages' then 'messages' else spec end;
  payload:=jsonb_build_object('limit',1);
  if spec='profile_videos' then
   payload:=payload||jsonb_build_object('author_id',author);
   select coalesce(jsonb_agg(dto order by t desc,id desc),'[]'::jsonb) into expected from
    (select private.community_video(a,x) dto,x.published_at t,x.id from public.short_videos x where x.user_id=author and x.status='published' and private.community_visible(a,x) order by x.published_at desc,x.id desc limit 2) q;
   select x.published_at,x.id into first_time,first_id from public.short_videos x where x.user_id=author and x.status='published' and private.community_visible(a,x) order by x.published_at desc,x.id desc limit 1;
  elsif spec in('conversations','base_conversations') then
   select coalesce(jsonb_agg(dto order by t desc,id desc),'[]'::jsonb) into expected from
    (select private.social_conversation(a,x) dto,x.updated_at t,x.id from public.social_conversations x where a in(x.low_id,x.high_id) and ((spec='conversations' and private.account_deletion_readonly(a,x)) or (private.social_available(x.low_id) and private.social_available(x.high_id) and not private.community_blocked(x.low_id,x.high_id))) order by x.updated_at desc,x.id desc limit 2) q;
   select (expected->0->>'updated_at')::timestamptz,(expected->0->>'id')::uuid into first_time,first_id;
  else
   payload:=payload||jsonb_build_object('conversation_id',case when spec='messages' then active_c else readonly_c end);
   select coalesce(jsonb_agg(dto order by t desc,id desc),'[]'::jsonb) into expected from
    (select private.social_message(a,x) dto,x.created_at t,x.id from public.social_messages x where x.conversation_id=case when spec='messages' then active_c else readonly_c end and (spec='messages' or x.sender_id=a) order by x.created_at desc,x.id desc limit 2) q;
   select (expected->0->>'created_at')::timestamptz,(expected->0->>'id')::uuid into first_time,first_id;
  end if;
  if jsonb_array_length(expected)=0 then raise exception 'fixture: % must be NONEMPTY',spec;end if;
  if spec in('messages','readonly_messages') and jsonb_array_length(expected)<>2 then raise exception 'fixture: % needs two rows for cursor boundary',spec;end if;
  if spec='base_conversations' then page:=private.social_action_before_deletion(a,s,action,payload);
  else page:=public.social_action(a,s,action,payload);end if;
  if page->'items' is distinct from jsonb_build_array(expected->0) then raise exception '% first row/projection mismatch',spec;end if;
  cursor:=jsonb_build_object('timestamp',first_time,'id',first_id);
  if jsonb_array_length(expected)=2 then
   if page->'next_cursor' is distinct from cursor then raise exception '% cursor does not mark last emitted row',spec;end if;
  elsif page->'next_cursor' is distinct from 'null'::jsonb then raise exception '% terminal cursor not null',spec;end if;
  -- Explicit boundary request also checks a one-row collection terminates correctly.
  if spec='base_conversations' then page2:=private.social_action_before_deletion(a,s,action,payload||jsonb_build_object('cursor',cursor));
  else page2:=public.social_action(a,s,action,payload||jsonb_build_object('cursor',cursor));end if;
  if page2->'items' is distinct from (case when jsonb_array_length(expected)=2 then jsonb_build_array(expected->1) else '[]'::jsonb end) then raise exception '% cursor boundary duplicate/skip',spec;end if;
  if spec='readonly_messages' then
   if page->'conversation'->>'read_only' is distinct from 'true' or page->'conversation'->'peer' is distinct from 'null'::jsonb or page->'conversation'->>'available' is distinct from 'false' or page->'conversation'->>'unread_count' is distinct from '0' then raise exception 'readonly identity/unread disclosure';end if;
   if exists(select 1 from jsonb_array_elements((page->'items')||(page2->'items')) x where x->>'sender_id' is distinct from a::text or x->>'is_owner' is distinct from 'true' or x->>'read_by_peer' is distinct from 'false') then raise exception 'readonly foreign message/read disclosure';end if;
   rejected:=false;
   begin perform public.social_action(a,s,'send_message',payload||jsonb_build_object('id',gen_random_uuid(),'body','must reject'));
   exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;rejected:=true;end;
   if not rejected then raise exception 'readonly mutation accepted';end if;
  end if;
  -- A failed session must never reach any row loop or return an empty success.
  if exists(select 1 from auth.sessions where id=bad_s) then raise exception 'fixture: random invalid session collision';end if;
  rejected:=false;
  begin
   if spec='base_conversations' then perform private.social_action_before_deletion(a,bad_s,action,payload);
   else perform public.social_action(a,bad_s,action,payload);end if;
  exception when raise_exception then if sqlerrm<>'invalid_session' then raise;end if;rejected:=true;end;
  if not rejected then raise exception '% invalid session accepted',spec;end if;
 end loop;
end $test$;
rollback;

-- Existing blocked peer remains denied by messages AND profile_videos; conversation
-- enumeration excludes that pair (it must not become deleted-peer read-only).
begin;
do $test$
declare a uuid:=current_setting('kiko.rows.actor')::uuid;s uuid:=current_setting('kiko.rows.session')::uuid;
 cid uuid:=current_setting('kiko.rows.blocked_conversation')::uuid;c public.social_conversations;
 peer uuid;spec text;payload jsonb;rejected boolean;p jsonb;pages int:=0;
begin
 select * into c from public.social_conversations where id=cid;
 if c.id is null or a not in(c.low_id,c.high_id) or not private.social_available(c.low_id) or not private.social_available(c.high_id) or not private.community_blocked(c.low_id,c.high_id) then raise exception 'fixture: existing blocked active pair required';end if;
 peer:=case when c.low_id=a then c.high_id else c.low_id end;
 foreach spec in array array['messages','profile_videos'] loop
  rejected:=false;payload:=jsonb_build_object('conversation_id',cid,'author_id',peer);
  begin perform public.social_action(a,s,spec,payload);
  exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;rejected:=true;end;
  if not rejected then raise exception '% blocked peer accepted',spec;end if;
 end loop;
 -- Iterate pages to avoid a false pass when the blocked row falls beyond page 1.
 payload:=jsonb_build_object('limit',20);
 loop
  pages:=pages+1;if pages>100 then raise exception 'fixture/list exceeds bounded 100 pages';end if;
  p:=public.social_action(a,s,'conversations',payload);
  if exists(select 1 from jsonb_array_elements(p->'items') x where x->>'id'=cid::text) then raise exception 'blocked conversation disclosed';end if;
  exit when p->'next_cursor'='null'::jsonb;
  payload:=payload||jsonb_build_object('cursor',p->'next_cursor');
 end loop;
end $test$;
rollback;
