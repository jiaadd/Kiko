-- Free China SiliconFlow travel chat. Historical OpenAI permission is never reused.
-- Provider secrets are configured separately in Edge Secrets, never SQL.
alter table private.ai_consents drop constraint ai_consents_version_check;
alter table private.ai_consents add constraint ai_consents_version_check check(version in ('openai-v1','siliconflow-v1'));
alter table private.ai_requests drop constraint ai_requests_consent_version_check;
alter table private.ai_requests add constraint ai_requests_consent_version_check check(consent_version in ('openai-v1','siliconflow-v1'));
create or replace function public.assistant_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}',p_provider_ready boolean default false,p_token_expires timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.ai_requests;c private.ai_conversations;v jsonb;items jsonb:='[]';tail jsonb;n integer:=0;lim integer:=coalesce((p_payload->>'limit')::int,20);ct timestamptz:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci uuid:=(p_payload->'cursor'->>'id')::uuid;q text;ctx jsonb;begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 insert into private.wallets(user_id) values(p_user_id) on conflict do nothing;
 perform 1 from private.wallets where user_id=p_user_id for update;
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 perform private.assistant_expire(p_user_id);
 if p_action='bootstrap' then
 select * into r from private.ai_requests where user_id=p_user_id and status='pending';
 if r.request_id is not null then select * into c from private.ai_conversations where user_id=p_user_id and id=r.conversation_id;
 else select * into c from private.ai_conversations where user_id=p_user_id order by created_at desc,id desc limit 1;end if;
 return jsonb_build_object('wallet',private.community_wallet(p_user_id),'price',5,'provider','SiliconFlow','provider_ready',p_provider_ready,'consent_version','siliconflow-v1','consent_accepted',coalesce((select accepted from private.ai_consents where user_id=p_user_id and version='siliconflow-v1'),false),'latest_conversation',case when c.id is not null then private.assistant_conversation(c) end,'pending_request',case when r.request_id is not null then private.assistant_request(r) end);
 elsif p_action in ('accept_consent','revoke_consent') then
 -- Older native clients echo the bootstrap version but show the old recipient.
 -- Require the new explicit recipient field before recording permission.
 if p_action='accept_consent' and (p_payload->>'version' is distinct from 'siliconflow-v1' or p_payload->>'recipient' is distinct from 'SiliconFlow') then raise exception 'invalid_request';end if;
 insert into private.ai_consents(user_id,version,accepted) values(p_user_id,'siliconflow-v1',p_action='accept_consent') on conflict(user_id) do update set version=excluded.version,accepted=excluded.accepted,updated_at=clock_timestamp();
 perform private.assistant_expire(p_user_id);
 return jsonb_build_object('consent_accepted',p_action='accept_consent','consent_version','siliconflow-v1');
 elsif p_action='create_conversation' then
 insert into private.ai_conversations(user_id,creation_request_id) values(p_user_id,(p_payload->>'request_id')::uuid) on conflict(user_id,creation_request_id) do nothing;
 select * into c from private.ai_conversations where user_id=p_user_id and creation_request_id=(p_payload->>'request_id')::uuid;
 return jsonb_build_object('conversation',private.assistant_conversation(c));
 elsif p_action='conversations' then
 for c in select * from private.ai_conversations where user_id=p_user_id and (ct is null or (created_at,id)<(ct,ci)) order by created_at desc,id desc limit lim+1 loop
 n:=n+1;if n>lim then return jsonb_build_object('items',items,'next_cursor',tail);end if;
 items:=items||jsonb_build_array(private.assistant_conversation(c));tail:=jsonb_build_object('timestamp',c.created_at,'id',c.id);
 end loop;return jsonb_build_object('items',items);
 elsif p_action='history' then
 if not exists(select 1 from private.ai_conversations where user_id=p_user_id and id=(p_payload->>'conversation_id')::uuid) then raise exception 'not_found';end if;
 for r in select * from private.ai_requests where user_id=p_user_id and conversation_id=(p_payload->>'conversation_id')::uuid and (ct is null or (created_at,request_id)<(ct,ci)) order by created_at desc,request_id desc limit lim+1 loop
 n:=n+1;if n>lim then return jsonb_build_object('items',items,'next_cursor',tail);end if;
 items:=items||jsonb_build_array(private.assistant_request(r));tail:=jsonb_build_object('timestamp',r.created_at,'id',r.request_id);
 end loop;return jsonb_build_object('items',items);
 elsif p_action='status' then
 select * into r from private.ai_requests where user_id=p_user_id and request_id=(p_payload->>'request_id')::uuid;
 if not found then raise exception 'not_found';end if;
 return jsonb_build_object('request',private.assistant_request(r),'wallet',private.community_wallet(p_user_id));
 elsif p_action='submit' then
 q:=btrim(p_payload->>'question');if q is null or char_length(q) not between 1 and 2000 then raise exception 'invalid_request';end if;
 select * into r from private.ai_requests where user_id=p_user_id and request_id=(p_payload->>'request_id')::uuid;
 if found then
 if r.conversation_id<>(p_payload->>'conversation_id')::uuid or r.question<>q then raise exception 'request_conflict';end if;
 return jsonb_build_object('request',private.assistant_request(r),'wallet',private.community_wallet(p_user_id));end if;
 if not exists(select 1 from private.ai_conversations where user_id=p_user_id and id=(p_payload->>'conversation_id')::uuid) then raise exception 'not_found';end if;
 if not exists(select 1 from private.ai_consents where user_id=p_user_id and version='siliconflow-v1' and accepted) then raise exception 'consent_required';end if;
 if not p_provider_ready then raise exception 'provider_unavailable';end if;
 if p_token_expires is null or p_token_expires<=clock_timestamp() then raise exception 'invalid_session';end if;
 if exists(select 1 from private.ai_requests where user_id=p_user_id and status='pending') then raise exception 'request_in_progress';end if;
 if (select available from private.wallets where user_id=p_user_id)<5 then raise exception 'insufficient_diamonds';end if;
 insert into private.ai_requests(user_id,request_id,conversation_id,question,session_id,token_expires_at,consent_version) values(p_user_id,(p_payload->>'request_id')::uuid,(p_payload->>'conversation_id')::uuid,q,p_session_id,p_token_expires,'siliconflow-v1') returning * into r;
 update private.wallets set available=available-5,reserved=reserved+5 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'ai:'||r.request_id||':reserve','ai_reserve',5);
 update private.ai_conversations set title=left(q,60) where user_id=p_user_id and id=r.conversation_id and not exists(select 1 from private.ai_requests where user_id=p_user_id and conversation_id=r.conversation_id and request_id<>r.request_id);
 select coalesce(jsonb_agg(jsonb_build_object('question',x.question,'answer',x.answer) order by x.created_at,x.request_id),'[]') into ctx from (select * from private.ai_requests where user_id=p_user_id and conversation_id=r.conversation_id and status='completed' order by created_at desc,request_id desc limit 6) x;
 return jsonb_build_object('request',private.assistant_request(r),'wallet',private.community_wallet(p_user_id),'_work',jsonb_build_object('fence',r.fence,'context',ctx));
 end if;raise exception 'invalid_request';
end $$;
-- Invalidate old permission and unfinished work under the same wallet-first lock order.
-- Completed historical answers and all ledger entries remain untouched.
do $$ declare u uuid;begin
 for u in select user_id from private.ai_consents where version='openai-v1'
 union select user_id from private.ai_requests where consent_version='openai-v1' and status='pending' order by user_id loop
  perform 1 from private.wallets where user_id=u for update;
  update private.ai_consents set accepted=false,updated_at=clock_timestamp() where user_id=u and version='openai-v1' and accepted;
  perform private.assistant_expire(u);
 end loop;
end $$;
update private.support_settings set faqs=(
 select jsonb_agg(case when item->>'id'='ai' then jsonb_set(item,'{body}',to_jsonb('You must allow sharing with SiliconFlow in China before sending. Completed replies cost 5 Diamonds. Provider limits or failures do not charge for an unsaved reply. You can review chat history and withdraw permission in the assistant. Check the status of an interrupted reply before retrying.'::text)) else item end order by ordinal)
 from jsonb_array_elements(faqs) with ordinality as entry(item,ordinal)
) where singleton;
revoke all on function public.assistant_action(uuid,uuid,text,jsonb,boolean,timestamptz) from public,anon,authenticated;
grant execute on function public.assistant_action(uuid,uuid,text,jsonb,boolean,timestamptz) to service_role;
