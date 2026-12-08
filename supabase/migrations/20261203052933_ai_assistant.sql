-- Module 5: durable private travel assistant. No network jobs or provider secrets.
create extension if not exists pg_cron with schema pg_catalog;
alter table private.diamond_ledger drop constraint diamond_ledger_kind_check;
alter table private.diamond_ledger add constraint diamond_ledger_kind_check check(kind in ('checkin','reserve','commit','release','purchase','refund','refund_reversal','ai_reserve','ai_commit','ai_release'));
create table private.ai_conversations (
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 creation_request_id uuid not null,title text not null default 'New chat' check(char_length(title) between 1 and 60),created_at timestamptz not null default clock_timestamp(),
 unique(user_id,creation_request_id),unique(user_id,id)
);
create index ai_conversations_owner_page on private.ai_conversations(user_id,created_at desc,id desc);
create table private.ai_consents (
 user_id uuid primary key references public.profiles(id) on delete cascade,version text not null check(version='openai-v1'),accepted boolean not null,updated_at timestamptz not null default clock_timestamp()
);
create table private.ai_requests (
 user_id uuid not null references public.profiles(id) on delete cascade,request_id uuid not null,conversation_id uuid not null,
 question text not null check(char_length(question) between 1 and 2000),answer text,
 price integer not null default 5 check(price=5),status text not null default 'pending' check(status in ('pending','completed','failed')),
 error_code text,created_at timestamptz not null default clock_timestamp(),completed_at timestamptz,
 session_id uuid not null,token_expires_at timestamptz not null,consent_version text not null check(consent_version='openai-v1'),
 fence uuid not null default gen_random_uuid(),expires_at timestamptz not null default clock_timestamp()+interval '90 seconds',
 primary key(user_id,request_id),foreign key(user_id,conversation_id) references private.ai_conversations(user_id,id) on delete cascade,
 check((status='pending' and answer is null and completed_at is null and error_code is null) or (status='completed' and answer is not null and char_length(btrim(answer)) between 1 and 12000 and completed_at is not null and error_code is null) or (status='failed' and answer is null and completed_at is not null and error_code is not null))
);
create unique index ai_one_pending on private.ai_requests(user_id) where status='pending';
create index ai_requests_history on private.ai_requests(user_id,conversation_id,created_at desc,request_id desc);
create index ai_requests_expiry on private.ai_requests(expires_at,user_id) where status='pending';
do $$ declare t text;begin
 foreach t in array array['ai_conversations','ai_consents','ai_requests'] loop
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;
end $$;
create function private.assistant_request(r private.ai_requests) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('request_id',r.request_id,'conversation_id',r.conversation_id,'question',r.question,'answer',r.answer,'status',r.status,'error_code',r.error_code,'created_at',r.created_at,'completed_at',r.completed_at);
$$;
create function private.assistant_conversation(c private.ai_conversations) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',c.id,'title',c.title,'created_at',c.created_at);
$$;
-- Caller/cron may enter here directly: wallet is ALWAYS the first row lock.
-- SKIP LOCKED keeps the minute reaper bounded; the next minute catches busy owners.
create function private.assistant_expire(u uuid) returns void language plpgsql security definer set search_path='' as $$
declare r private.ai_requests;reason text;begin
 perform 1 from private.wallets where user_id=u for update skip locked;if not found then return;end if;
 for r in select * from private.ai_requests where user_id=u and status='pending' for update loop
 reason:=case when r.expires_at<=clock_timestamp() then 'request_expired'
 when not private.social_live(u,r.session_id) or r.token_expires_at<=clock_timestamp() then 'invalid_session'
 when not exists(select 1 from private.ai_consents where user_id=u and accepted and version=r.consent_version) then 'consent_required' end;
 if reason is not null then
 update private.ai_requests set status='failed',error_code=reason,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=u and request_id=r.request_id and status='pending' and fence=r.fence;
 if found then
 update private.wallets set available=available+5,reserved=reserved-5 where user_id=u;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'ai:'||r.request_id||':release','ai_release',5);
 end if;end if;
 end loop;
end $$;
create function private.assistant_reap() returns void language plpgsql security definer set search_path='' as $$
declare u uuid;begin
 for u in select user_id from private.ai_requests where status='pending' and expires_at<=clock_timestamp() order by expires_at limit 100 loop
 perform private.assistant_expire(u);
 end loop;
end $$;
create function public.assistant_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}',p_provider_ready boolean default false,p_token_expires timestamptz default null) returns jsonb language plpgsql security definer set search_path='' as $$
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
 return jsonb_build_object('wallet',private.community_wallet(p_user_id),'price',5,'provider','OpenAI','provider_ready',p_provider_ready,'consent_version','openai-v1','consent_accepted',coalesce((select accepted from private.ai_consents where user_id=p_user_id and version='openai-v1'),false),'latest_conversation',case when c.id is not null then private.assistant_conversation(c) end,'pending_request',case when r.request_id is not null then private.assistant_request(r) end);
 elsif p_action in ('accept_consent','revoke_consent') then
 if p_action='accept_consent' and p_payload->>'version' is distinct from 'openai-v1' then raise exception 'invalid_request';end if;
 insert into private.ai_consents(user_id,version,accepted) values(p_user_id,'openai-v1',p_action='accept_consent') on conflict(user_id) do update set version=excluded.version,accepted=excluded.accepted,updated_at=clock_timestamp();
 perform private.assistant_expire(p_user_id);
 return jsonb_build_object('consent_accepted',p_action='accept_consent','consent_version','openai-v1');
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
 if not exists(select 1 from private.ai_consents where user_id=p_user_id and version='openai-v1' and accepted) then raise exception 'consent_required';end if;
 if not p_provider_ready then raise exception 'provider_unavailable';end if;
 if p_token_expires is null or p_token_expires<=clock_timestamp() then raise exception 'invalid_session';end if;
 if exists(select 1 from private.ai_requests where user_id=p_user_id and status='pending') then raise exception 'request_in_progress';end if;
 if (select available from private.wallets where user_id=p_user_id)<5 then raise exception 'insufficient_diamonds';end if;
 insert into private.ai_requests(user_id,request_id,conversation_id,question,session_id,token_expires_at,consent_version) values(p_user_id,(p_payload->>'request_id')::uuid,(p_payload->>'conversation_id')::uuid,q,p_session_id,p_token_expires,'openai-v1') returning * into r;
 update private.wallets set available=available-5,reserved=reserved+5 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'ai:'||r.request_id||':reserve','ai_reserve',5);
 update private.ai_conversations set title=left(q,60) where user_id=p_user_id and id=r.conversation_id and not exists(select 1 from private.ai_requests where user_id=p_user_id and conversation_id=r.conversation_id and request_id<>r.request_id);
 select coalesce(jsonb_agg(jsonb_build_object('question',x.question,'answer',x.answer) order by x.created_at,x.request_id),'[]') into ctx from (select * from private.ai_requests where user_id=p_user_id and conversation_id=r.conversation_id and status='completed' order by created_at desc,request_id desc limit 6) x;
 return jsonb_build_object('request',private.assistant_request(r),'wallet',private.community_wallet(p_user_id),'_work',jsonb_build_object('fence',r.fence,'context',ctx));
 end if;raise exception 'invalid_request';
end $$;
create function public.assistant_finish(p_user_id uuid,p_request_id uuid,p_fence uuid,p_answer text default null,p_error text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare r private.ai_requests;reason text;begin
 perform 1 from private.wallets where user_id=p_user_id for update;
 select * into r from private.ai_requests where user_id=p_user_id and request_id=p_request_id for update;
 if not found then raise exception 'not_found';end if;
 if r.status='pending' and r.fence=p_fence then
 reason:=case when r.expires_at<=clock_timestamp() then 'request_expired'
 when not private.social_live(p_user_id,r.session_id) or r.token_expires_at<=clock_timestamp() then 'invalid_session'
 when not exists(select 1 from private.ai_consents where user_id=p_user_id and accepted and version=r.consent_version) then 'consent_required'
 when p_error is not null or p_answer is null or char_length(btrim(p_answer)) not between 1 and 12000 then 'generation_failed' end;
 if reason is null then
 update private.ai_requests set status='completed',answer=btrim(p_answer),completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=p_user_id and request_id=p_request_id;
 update private.wallets set reserved=reserved-5 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'ai:'||p_request_id||':commit','ai_commit',5);
 else
 update private.ai_requests set status='failed',error_code=reason,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=p_user_id and request_id=p_request_id;
 update private.wallets set available=available+5,reserved=reserved-5 where user_id=p_user_id;
 insert into private.diamond_ledger(user_id,event_key,kind,amount) values(p_user_id,'ai:'||p_request_id||':release','ai_release',5);
 end if;end if;
 -- Returning an error marker instead of raising preserves the release transaction.
 if not private.social_live(p_user_id,r.session_id) or r.token_expires_at<=clock_timestamp() then return jsonb_build_object('_invalid_session',true);end if;
 select * into r from private.ai_requests where user_id=p_user_id and request_id=p_request_id;
 return jsonb_build_object('request',private.assistant_request(r),'wallet',private.community_wallet(p_user_id));
end $$;
revoke all on function private.assistant_request(private.ai_requests),private.assistant_conversation(private.ai_conversations),private.assistant_expire(uuid),private.assistant_reap() from public,anon,authenticated;
revoke all on function public.assistant_action(uuid,uuid,text,jsonb,boolean,timestamptz),public.assistant_finish(uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.assistant_action(uuid,uuid,text,jsonb,boolean,timestamptz),public.assistant_finish(uuid,uuid,uuid,text,text),private.assistant_expire(uuid) to service_role;
-- Fixed owner-run SQL only. Reapplying the scheduling statement never duplicates it.
select cron.schedule('kiko-assistant-expiry','* * * * *','select private.assistant_reap()');
