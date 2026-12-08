-- AI companion is an additive domain. Existing accounts, balances and travel data stay intact.
alter table private.diamond_ledger drop constraint diamond_ledger_kind_check;
alter table private.diamond_ledger add constraint diamond_ledger_kind_check check(kind in ('checkin','reserve','commit','release','purchase','refund','refund_reversal','ai_reserve','ai_commit','ai_release','promotional','trip_reserve','trip_commit','trip_release','companion_reserve','companion_reply','companion_release','companion_photo'));

create table private.companion_roles(
 id text primary key,name text not null,age integer not null check(age>=25),description text not null,tags text[] not null,
 hero_asset text not null,active boolean not null default true,sort_order integer not null
);
insert into private.companion_roles values
 ('luna','Luna',28,'Warm, curious and gently playful. She loves slow mornings, books and finding joy in ordinary days.',array['Warm','Playful','Curious'],'companion_luna',true,1),
 ('sophie','Sophie',27,'Sweet, thoughtful and romantic. She enjoys art, cafes and conversations that make a day feel brighter.',array['Sweet','Gentle','Romantic'],'companion_sophie',true,2),
 ('ava','Ava',30,'Calm, witty and adventurous. She loves nature, new ideas and making space for honest conversation.',array['Calm','Witty','Adventurous'],'companion_ava',true,3);
create table private.companion_settings(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 age_state boolean,consent_version text,role_id text references private.companion_roles,
 display_name text not null default '' check(char_length(display_name)<=60),time_zone text not null default 'UTC',
 appearance text not null default 'system' check(appearance in ('light','dark','system')),
 personality jsonb not null default '{"playfulness":0.5,"verbosity":0.35,"depth":0.4,"energy":0.5,"continuity":0.5}',
 memory_enabled boolean not null default false,memory_context_since timestamptz not null default '-infinity',context_version bigint not null default 1,memory_version bigint not null default 1,
 updated_at timestamptz not null default clock_timestamp()
);
create table private.companion_conversations(
 id uuid primary key,user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null default 'New conversation',created_at timestamptz not null default clock_timestamp(),deleted_at timestamptz,
 unique(user_id,id)
);
create index companion_conversations_owner on private.companion_conversations(user_id,created_at desc,id desc) where deleted_at is null;
create table private.companion_requests(
 user_id uuid not null references public.profiles(id) on delete cascade,id uuid not null,
 conversation_id uuid not null,role_id text not null references private.companion_roles,
 question text not null check(char_length(question)<=2000),answer text,error text,payload_hash bytea not null,
 status text not null default 'pending' check(status in ('pending','completed','failed')),
 session_id uuid not null,token_expires_at timestamptz not null,
 context_version bigint not null,memory_version bigint not null,fence uuid not null default gen_random_uuid(),
 audio_path text,audio_duration numeric,created_at timestamptz not null default clock_timestamp(),
 expires_at timestamptz not null default clock_timestamp()+interval '120 seconds',completed_at timestamptz,
 primary key(user_id,id),foreign key(user_id,conversation_id) references private.companion_conversations(user_id,id) on delete cascade
);
create unique index companion_one_pending on private.companion_requests(user_id) where status='pending';
create index companion_request_expiry on private.companion_requests(expires_at,user_id) where status='pending';
create index companion_requests_chat on private.companion_requests(user_id,conversation_id,created_at);
create table private.companion_photos(
 id uuid primary key default gen_random_uuid(),role_id text not null references private.companion_roles,
 slug text not null,title text not null,tags jsonb not null,preview_asset text not null,storage_path text not null unique,
 active boolean not null default true,sort_order integer not null default 0,unique(role_id,slug)
);
create table private.companion_photo_rights(
 user_id uuid not null references public.profiles(id) on delete cascade,photo_id uuid not null references private.companion_photos,
 purchased_at timestamptz not null default clock_timestamp(),primary key(user_id,photo_id)
);
create index companion_rights_photo on private.companion_photo_rights(photo_id);
create table private.companion_entries(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 conversation_id uuid not null,kind text not null check(kind in ('reply','photo')),role_id text not null references private.companion_roles,
 question text,answer text,photo_id uuid references private.companion_photos,audio_path text,audio_duration numeric,
 created_at timestamptz not null default clock_timestamp(),foreign key(user_id,conversation_id) references private.companion_conversations(user_id,id) on delete cascade
);
create index companion_entries_page on private.companion_entries(user_id,conversation_id,created_at desc,id desc);
create index companion_entries_photo on private.companion_entries(photo_id) where photo_id is not null;
create table private.companion_memories(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 160),created_at timestamptz not null default clock_timestamp(),unique(user_id,body)
);
create table private.companion_quotes(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 role_id text not null references private.companion_roles,photo_ids uuid[] not null,price integer not null check(price>0),
 created_at timestamptz not null default clock_timestamp(),expires_at timestamptz not null default clock_timestamp()+interval '5 minutes'
);
create index companion_quotes_owner on private.companion_quotes(user_id,expires_at);
create table private.companion_purchases(
 user_id uuid not null references public.profiles(id) on delete cascade,request_id uuid not null,payload_hash bytea not null,
 photo_ids uuid[] not null,price integer not null check(price>=0),created_at timestamptz not null default clock_timestamp(),primary key(user_id,request_id)
);
create table private.companion_audio(
 user_id uuid not null references public.profiles(id) on delete cascade,request_id uuid not null,path text not null unique,
 attached boolean not null default false,discarded boolean not null default false,created_at timestamptz not null default clock_timestamp(),primary key(user_id,request_id)
);
create table private.companion_reports(
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id) on delete cascade,
 entry_id uuid not null,reason text not null check(reason in ('inappropriate','incorrect','harmful','other')),
 status text not null default 'pending' check(status in ('pending','reviewing','resolved','dismissed')),
 created_at timestamptz not null default clock_timestamp(),unique(user_id,entry_id),foreign key(entry_id) references private.companion_entries(id) on delete cascade
);
do $$ declare t text;begin
 foreach t in array array['companion_roles','companion_settings','companion_conversations','companion_requests','companion_photos','companion_photo_rights','companion_entries','companion_memories','companion_quotes','companion_purchases','companion_audio','companion_reports'] loop
  execute format('alter table private.%I enable row level security',t);
  execute format('revoke all on private.%I from public,anon,authenticated',t);
 end loop;
end $$;

create function private.companion_photo_value(u uuid,p private.companion_photos) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',p.id,'role_id',p.role_id,'title',p.title,'tags',p.tags,'preview_asset',p.preview_asset,
 'unlocked',exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=p.id),
 '_photo_path',case when exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=p.id) then p.storage_path end);
$$;
create function private.companion_request_value(r private.companion_requests) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',r.id,'conversation_id',r.conversation_id,'status',r.status,'question',r.question,'answer',r.answer,'error',r.error,'created_at',r.created_at);
$$;
create function private.companion_expire(u uuid,force_reason text default null) returns void language plpgsql security definer set search_path='' as $$
declare r private.companion_requests;s private.companion_settings;reason text;begin
 perform 1 from private.wallets where user_id=u for update;
 select * into s from private.companion_settings where user_id=u;
 for r in select * from private.companion_requests where user_id=u and status='pending' for update loop
  reason:=coalesce(force_reason,case when r.expires_at<=clock_timestamp() then 'request_expired'
   when not coalesce(private.social_live(u,r.session_id),false) or r.token_expires_at<=clock_timestamp() then 'invalid_session'
   when s.age_state is distinct from true then 'age_required'
   when s.consent_version is distinct from 'companion-v1' then 'consent_required'
   when s.context_version<>r.context_version or s.memory_version<>r.memory_version then 'context_changed' end);
  if reason is not null then
   update private.companion_requests set status='failed',error=reason,completed_at=clock_timestamp(),fence=gen_random_uuid() where user_id=u and id=r.id and status='pending';
   update private.wallets set available=available+5,reserved=reserved-5 where user_id=u;
   insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'companion:'||r.id||':release','companion_release',5);
   update private.companion_audio set discarded=true where user_id=u and request_id=r.id and not attached;
  end if;
 end loop;
end $$;
create function private.companion_reap() returns void language plpgsql security definer set search_path='' as $$
declare u uuid;begin
 for u in select user_id from private.companion_requests where status='pending' and expires_at<=clock_timestamp() order by expires_at limit 100 loop perform private.companion_expire(u);end loop;
 delete from private.companion_quotes where expires_at<clock_timestamp()-interval '1 day';
 update private.companion_audio set discarded=true where not attached and created_at<clock_timestamp()-interval '3 hours';
end $$;

create function public.companion_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}',p_provider_ready boolean default false,p_token_expires timestamptz default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=p_user_id;s private.companion_settings;r private.companion_requests;c private.companion_conversations;
 p private.companion_photos;q private.companion_quotes;buy private.companion_purchases;v jsonb;items jsonb;ctx jsonb;h bytea;
 ids uuid[];cost integer;amount integer;n integer;pid uuid;cid uuid;changes jsonb;role text;object_path text;cv boolean;allowed text[];
begin
 if not coalesce(private.social_live(u,p_session_id),false) then raise exception 'invalid_session';end if;
 if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'invalid_request';end if;
 insert into private.wallets(user_id) values(u) on conflict do nothing;
 perform 1 from private.wallets where user_id=u for update;
 insert into private.companion_settings(user_id) values(u) on conflict do nothing;
 select * into s from private.companion_settings where user_id=u for update;
 perform private.companion_expire(u);
 if p_action='bootstrap' then
  select coalesce(jsonb_agg(to_jsonb(x)-'active'-'sort_order' order by sort_order),'[]') into items from private.companion_roles x where active;
  select private.companion_request_value(x) into v from private.companion_requests x where user_id=u and status='pending';
  return jsonb_build_object('settings',to_jsonb(s)-'user_id','roles',items,'wallet',private.community_wallet(u),'pending',v,'ready',p_provider_ready);
 elsif p_action='age' then
  if jsonb_typeof(p_payload->'is_adult') is distinct from 'boolean' then raise exception 'invalid_request';end if;
  if s.age_state=false and (p_payload->>'is_adult')::boolean then raise exception 'age_required';end if;
  update private.companion_settings set age_state=(p_payload->>'is_adult')::boolean,context_version=context_version+1,updated_at=clock_timestamp() where user_id=u returning * into s;
  perform private.companion_expire(u);return jsonb_build_object('settings',to_jsonb(s)-'user_id');
 elsif p_action='consent' then
  if p_payload->>'version' is distinct from 'companion-v1' or jsonb_typeof(p_payload->'accept') is distinct from 'boolean' then raise exception 'invalid_request';end if;
  if (p_payload->>'accept')::boolean and s.age_state is distinct from true then raise exception 'age_required';end if;
  update private.companion_settings set consent_version=case when (p_payload->>'accept')::boolean then 'companion-v1' else null end,context_version=context_version+1,memory_version=memory_version+1,updated_at=clock_timestamp() where user_id=u returning * into s;
  perform private.companion_expire(u);return jsonb_build_object('settings',to_jsonb(s)-'user_id');
 elsif p_action='preferences' then
  changes:=p_payload->'changes';allowed:=array['role_id','display_name','time_zone','appearance','personality','memory_enabled'];
  if jsonb_typeof(changes) is distinct from 'object' or changes-allowed<>'{}' or changes='{}' then raise exception 'invalid_request';end if;
  if changes?'role_id' and not exists(select 1 from private.companion_roles where id=changes->>'role_id' and active) then raise exception 'not_found';end if;
  if changes?'display_name' and (jsonb_typeof(changes->'display_name')<>'string' or char_length(changes->>'display_name')>60) then raise exception 'invalid_request';end if;
  if changes?'time_zone' and not exists(select 1 from pg_timezone_names where name=changes->>'time_zone') then raise exception 'invalid_request';end if;
  if changes?'appearance' and (changes->>'appearance' not in ('light','dark','system') or jsonb_typeof(changes->'appearance')<>'string') then raise exception 'invalid_request';end if;
  if changes?'memory_enabled' and jsonb_typeof(changes->'memory_enabled')<>'boolean' then raise exception 'invalid_request';end if;
  if changes?'personality' then
   if jsonb_typeof(changes->'personality') is distinct from 'object' or not ((changes->'personality')?&array['playfulness','verbosity','depth','energy','continuity']) or (changes->'personality')-array['playfulness','verbosity','depth','energy','continuity']<>'{}' then raise exception 'invalid_request';end if;
   for role,v in select key,value from jsonb_each(changes->'personality') loop if jsonb_typeof(v)<>'number' or (v#>>'{}')::numeric not between 0 and 1 then raise exception 'invalid_request';end if;end loop;
  end if;
  cv:=changes ?| array['role_id','display_name','time_zone','personality','memory_enabled'];
  update private.companion_settings set role_id=coalesce(changes->>'role_id',role_id),display_name=coalesce(changes->>'display_name',display_name),time_zone=coalesce(changes->>'time_zone',time_zone),appearance=coalesce(changes->>'appearance',appearance),personality=coalesce(changes->'personality',personality),memory_enabled=coalesce((changes->>'memory_enabled')::boolean,memory_enabled),context_version=context_version+case when cv then 1 else 0 end,memory_version=memory_version+case when changes?'memory_enabled' then 1 else 0 end,memory_context_since=case when changes?'memory_enabled' then clock_timestamp() else memory_context_since end,updated_at=clock_timestamp() where user_id=u returning * into s;
  perform private.companion_expire(u);return jsonb_build_object('settings',to_jsonb(s)-'user_id');
 elsif p_action in ('memories','delete_memory','clear_memories') then
  if p_action<>'memories' then
   if p_action='clear_memories' then delete from private.companion_memories where user_id=u;
   else delete from private.companion_memories where user_id=u and id=(p_payload->>'memory_id')::uuid;end if;
   update private.companion_settings set context_version=context_version+1,memory_version=memory_version+1,memory_context_since=clock_timestamp() where user_id=u returning * into s;
   perform private.companion_expire(u);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',id,'body',body,'created_at',created_at) order by created_at desc),'[]') into items from private.companion_memories where user_id=u;
  return jsonb_build_object('items',items,'settings',to_jsonb(s)-'user_id');
 elsif p_action='discard_audio' then
  update private.companion_audio a set discarded=true where a.user_id=u and a.path=p_payload->>'path' and not a.attached returning a.path into object_path;
  return jsonb_build_object('_discard_audio',object_path,'ok',true);
 elsif p_action='delete_chat' then
  cid:=(p_payload->>'conversation_id')::uuid;
  if not exists(select 1 from private.companion_conversations where user_id=u and id=cid) then raise exception 'not_found';end if;
  if exists(select 1 from private.companion_requests where user_id=u and conversation_id=cid and status='pending') then perform private.companion_expire(u,'chat_deleted');end if;
  update private.companion_audio a set discarded=true,attached=false where user_id=u and exists(select 1 from private.companion_requests chat_request where chat_request.user_id=u and chat_request.conversation_id=cid and chat_request.audio_path=a.path);
  delete from private.companion_entries where user_id=u and conversation_id=cid;
  update private.companion_requests set question='',answer=null,audio_path=null,audio_duration=null where user_id=u and conversation_id=cid;
  update private.companion_conversations set title='Deleted conversation',deleted_at=clock_timestamp() where user_id=u and id=cid;
  return jsonb_build_object('ok',true);
 end if;
 if s.age_state is distinct from true then raise exception 'age_required';end if;
 if p_action in ('new_chat','submit','prepare_audio') and s.consent_version is distinct from 'companion-v1' then raise exception 'consent_required';end if;
 if p_action='new_chat' then
  cid:=(p_payload->>'request_id')::uuid;
  insert into private.companion_conversations(id,user_id) values(cid,u) on conflict do nothing;
  select * into c from private.companion_conversations where id=cid and user_id=u and deleted_at is null;
  if not found then raise exception 'not_found';end if;
  return jsonb_build_object('conversation',to_jsonb(c)-'user_id'-'deleted_at');
 elsif p_action='conversations' then
  select coalesce(jsonb_agg(to_jsonb(x)-'user_id'-'deleted_at' order by created_at desc,id desc),'[]') into items from (select * from private.companion_conversations page_chat where page_chat.user_id=u and page_chat.deleted_at is null and (not(p_payload?'before') or (page_chat.created_at,page_chat.id)<(select cursor_chat.created_at,cursor_chat.id from private.companion_conversations cursor_chat where cursor_chat.user_id=u and cursor_chat.id=(p_payload->>'before')::uuid)) order by created_at desc,id desc limit 100)x;
  return jsonb_build_object('items',items,'next_before',case when jsonb_array_length(items)=100 then items->(-1)->>'id' end);
 elsif p_action='history' then
  cid:=(p_payload->>'conversation_id')::uuid;
  select * into c from private.companion_conversations where user_id=u and id=cid and deleted_at is null;
  if not found then raise exception 'not_found';end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'conversation_id',e.conversation_id,'kind',e.kind,'role_id',e.role_id,'question',e.question,'answer',e.answer,'audio_duration',e.audio_duration,'_audio_path',e.audio_path,'created_at',e.created_at,'photo',case when e.photo_id is not null then private.companion_photo_value(u,photo_entry_source) end) order by e.created_at,e.id),'[]') into items
  from (select * from private.companion_entries x where x.user_id=u and x.conversation_id=cid and (not(p_payload?'before') or (x.created_at,x.id)<(select created_at,id from private.companion_entries where user_id=u and conversation_id=cid and id=(p_payload->>'before')::uuid)) order by created_at desc,id desc limit 50)e left join private.companion_photos photo_entry_source on photo_entry_source.id=e.photo_id;
  return jsonb_build_object('items',items,'conversation',to_jsonb(c)-'user_id'-'deleted_at');
 elsif p_action='audio' then
  select jsonb_build_object('_audio_path',audio_entry.audio_path,'audio_duration',audio_entry.audio_duration) into v from private.companion_entries audio_entry join private.companion_conversations audio_chat on audio_chat.id=audio_entry.conversation_id and audio_chat.user_id=u and audio_chat.deleted_at is null where audio_entry.user_id=u and audio_entry.id=(p_payload->>'entry_id')::uuid and audio_entry.audio_path is not null;
  if not found then raise exception 'not_found';end if;return v;
 elsif p_action='prepare_audio' then
  if s.role_id is null then raise exception 'role_required';end if;
  pid:=(p_payload->>'request_id')::uuid;object_path:=u::text||'/'||pid::text||'.m4a';
  insert into private.companion_audio(user_id,request_id,path) values(u,pid,object_path) on conflict do nothing;
  if not exists(select 1 from private.companion_audio where user_id=u and request_id=pid and not attached and not discarded and created_at>clock_timestamp()-interval '2 hours') then raise exception 'request_conflict';end if;
  return jsonb_build_object('_upload_path',object_path,'path',object_path);
 elsif p_action in ('submit','status') then
  pid:=(p_payload->>'request_id')::uuid;
  select * into r from private.companion_requests where user_id=u and id=pid;
  if found then
   if p_action='submit' and r.payload_hash is distinct from extensions.digest(convert_to(p_payload::text,'UTF8'),'sha256') then raise exception 'request_conflict';end if;
   return jsonb_build_object('request',private.companion_request_value(r),'wallet',private.community_wallet(u));
  elsif p_action='status' then raise exception 'not_found';end if;
  if not p_provider_ready then raise exception 'provider_unavailable';end if;
  if s.role_id is null then raise exception 'role_required';end if;
  cid:=(p_payload->>'conversation_id')::uuid;
  if not exists(select 1 from private.companion_conversations where user_id=u and id=cid and deleted_at is null) then raise exception 'not_found';end if;
  if exists(select 1 from private.companion_requests where user_id=u and status='pending') then raise exception 'request_in_progress';end if;
  if (select count(*) from private.companion_requests where user_id=u and created_at>clock_timestamp()-interval '1 hour')>=60 then raise exception 'rate_limited';end if;
  if p_token_expires is null or p_token_expires<=clock_timestamp() then raise exception 'invalid_session';end if;
  if char_length(btrim(p_payload->>'question')) not between 1 and 2000 then raise exception 'invalid_request';end if;
  if p_payload?'audio_path' then
   if p_payload->>'audio_path'<>u::text||'/'||pid::text||'.m4a' or (p_payload->>'audio_duration')::numeric not between 0.2 and 60 or not exists(select 1 from private.companion_audio where user_id=u and request_id=pid and path=p_payload->>'audio_path' and not attached and not discarded) or not exists(select 1 from storage.objects where bucket_id='companion-audio' and name=p_payload->>'audio_path' and (metadata->>'size')::bigint between 1 and 5242880) then raise exception 'invalid_audio';end if;
  end if;
  update private.wallets set available=available-5,reserved=reserved+5 where user_id=u and available>=5 and refund_debt=0;
  if not found then raise exception 'insufficient_diamonds';end if;
  insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'companion:'||pid||':reserve','companion_reserve',5);
  insert into private.companion_requests(user_id,id,conversation_id,role_id,question,payload_hash,session_id,token_expires_at,context_version,memory_version,audio_path,audio_duration) values(u,pid,cid,s.role_id,btrim(p_payload->>'question'),extensions.digest(convert_to(p_payload::text,'UTF8'),'sha256'),p_session_id,p_token_expires,s.context_version,s.memory_version,p_payload->>'audio_path',(p_payload->>'audio_duration')::numeric) returning * into r;
  select jsonb_build_object('role',(select to_jsonb(x)-'active'-'sort_order' from private.companion_roles x where id=s.role_id),'settings',jsonb_build_object('display_name',s.display_name,'time_zone',s.time_zone,'personality',s.personality,'memory_enabled',s.memory_enabled),'memories',case when s.memory_enabled then (select coalesce(jsonb_agg(body),'[]') from (select body from private.companion_memories where user_id=u order by created_at desc limit 20)m) else '[]'::jsonb end,'history',(select coalesce(jsonb_agg(jsonb_build_object('question',question,'answer',answer) order by created_at),'[]') from (select question,answer,created_at from private.companion_entries where user_id=u and conversation_id=cid and kind='reply' and created_at>s.memory_context_since order by created_at desc limit 6)e)) into ctx;
  return jsonb_build_object('request',private.companion_request_value(r),'wallet',private.community_wallet(u),'_work',jsonb_build_object('fence',r.fence,'context',ctx));
 elsif p_action='report' then
  if not exists(select 1 from private.companion_entries where user_id=u and id=(p_payload->>'entry_id')::uuid) then raise exception 'not_found';end if;
  insert into private.companion_reports(user_id,entry_id,reason) values(u,(p_payload->>'entry_id')::uuid,p_payload->>'reason') on conflict(user_id,entry_id) do nothing;
  return jsonb_build_object('ok',true);
 elsif p_action='photos' then
  select coalesce(jsonb_agg(private.companion_photo_value(u,x) order by sort_order,id),'[]') into items from private.companion_photos x where role_id=s.role_id and (active or exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=x.id));
  return jsonb_build_object('items',items);
 elsif p_action='photo' then
  select ph.* into p from private.companion_photos ph where ph.id=(p_payload->>'photo_id')::uuid and (ph.active or exists(select 1 from private.companion_photo_rights pr where pr.user_id=u and pr.photo_id=ph.id));
  if not found then raise exception 'not_found';end if;return jsonb_build_object('photo',private.companion_photo_value(u,p));
 elsif p_action='offers' then
  delete from private.companion_quotes where user_id=u and expires_at<clock_timestamp();
  select array_agg(id order by sort_order,id) into ids from private.companion_photos offer_photo where role_id=s.role_id and active and not exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=offer_photo.id);
  items:='[]';
  foreach n in array array[2,4,6,8] loop
   if coalesce(array_length(ids,1),0)>=n then
    insert into private.companion_quotes(user_id,role_id,photo_ids,price) values(u,s.role_id,ids[1:n],n*9) returning * into q;
    items:=items||jsonb_build_array(jsonb_build_object('id',q.id,'count',n,'price',q.price,'expires_at',q.expires_at,'photos',(select jsonb_agg(private.companion_photo_value(u,qp) order by qp.sort_order,qp.id) from private.companion_photos qp where qp.id=any(q.photo_ids))));
   end if;
  end loop;
  return jsonb_build_object('items',items);
 elsif p_action='unlock' then
  if s.consent_version is distinct from 'companion-v1' then raise exception 'consent_required';end if;
  pid:=(p_payload->>'request_id')::uuid;h:=extensions.digest(convert_to(p_payload::text,'UTF8'),'sha256');
  select * into buy from private.companion_purchases where user_id=u and request_id=pid;
  if found then
   if buy.payload_hash<>h then raise exception 'request_conflict';end if;
   select coalesce(jsonb_agg(private.companion_photo_value(u,x)),'[]') into items from private.companion_photos x where id=any(buy.photo_ids);
   return jsonb_build_object('items',items,'wallet',private.community_wallet(u),'charged',buy.price);
  end if;
  if p_payload?'photo_id' then
   select ph.* into p from private.companion_photos ph where ph.id=(p_payload->>'photo_id')::uuid and (ph.active or exists(select 1 from private.companion_photo_rights pr where pr.user_id=u and pr.photo_id=ph.id));
   if not found then raise exception 'not_found';end if;ids:=array[p.id];cost:=11;
   if exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=p.id) then cost:=0;end if;
  else
   select * into q from private.companion_quotes where id=(p_payload->>'quote_id')::uuid and user_id=u and role_id=s.role_id and expires_at>clock_timestamp();
   if not found or exists(select 1 from private.companion_photo_rights where user_id=u and photo_id=any(q.photo_ids)) or exists(select 1 from unnest(q.photo_ids) as x(photo_id) where not exists(select 1 from private.companion_photos ph where ph.id=x.photo_id and ph.active)) then raise exception 'quote_changed';end if;
   ids:=q.photo_ids;cost:=q.price;
  end if;
  if p_payload?'conversation_id' then
   cid:=(p_payload->>'conversation_id')::uuid;
   if not exists(select 1 from private.companion_conversations where user_id=u and id=cid and deleted_at is null) then raise exception 'not_found';end if;
  else cid:=null;end if;
  if cost>0 then
   update private.wallets set available=available-cost where user_id=u and available>=cost and refund_debt=0;
   if not found then raise exception 'insufficient_diamonds';end if;
   insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'companion:photo:'||pid,'companion_photo',cost);
  end if;
  insert into private.companion_purchases(user_id,request_id,payload_hash,photo_ids,price) values(u,pid,h,ids,cost);
  foreach pid in array ids loop
   insert into private.companion_photo_rights(user_id,photo_id) values(u,pid) on conflict do nothing;
   if cid is not null and cost>0 then insert into private.companion_entries(user_id,conversation_id,kind,role_id,photo_id) select u,cid,'photo',role_id,id from private.companion_photos where id=pid;end if;
  end loop;
  select coalesce(jsonb_agg(private.companion_photo_value(u,x)),'[]') into items from private.companion_photos x where id=any(ids);
  return jsonb_build_object('items',items,'wallet',private.community_wallet(u),'charged',cost);
 end if;
 raise exception 'invalid_request';
end $$;

create function public.companion_finish(p_user_id uuid,p_request_id uuid,p_fence uuid,p_result jsonb,p_error text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=p_user_id;r private.companion_requests;s private.companion_settings;fact jsonb;begin
 perform 1 from private.wallets where user_id=u for update;
 if not found then return jsonb_build_object('_invalid_session',true);end if;
 perform private.companion_expire(u);
 select * into r from private.companion_requests where user_id=u and id=p_request_id for update;
 if not found then return jsonb_build_object('_invalid_session',true);end if;
 if r.status<>'pending' or r.fence<>p_fence then return jsonb_build_object('request',private.companion_request_value(r),'wallet',private.community_wallet(u));end if;
 if p_error is not null or jsonb_typeof(p_result->'reply') is distinct from 'string' or char_length(btrim(p_result->>'reply')) not between 1 and 4000 then
  perform private.companion_expire(u,coalesce(p_error,'generation_failed'));
 else
  select * into s from private.companion_settings where user_id=u for update;
  update private.companion_requests set status='completed',answer=btrim(p_result->>'reply'),completed_at=clock_timestamp() where user_id=u and id=r.id returning * into r;
  update private.wallets set reserved=reserved-5 where user_id=u;
  insert into private.diamond_ledger(user_id,event_key,kind,amount) values(u,'companion:'||r.id||':commit','companion_reply',5);
  insert into private.companion_entries(id,user_id,conversation_id,kind,role_id,question,answer,audio_path,audio_duration) values(r.id,u,r.conversation_id,'reply',r.role_id,r.question,r.answer,r.audio_path,r.audio_duration);
  update private.companion_conversations set title=left(r.question,60) where user_id=u and id=r.conversation_id and title='New conversation';
  update private.companion_audio set attached=true where user_id=u and request_id=r.id and not discarded;
  if s.memory_enabled and jsonb_typeof(p_result->'memories')='array' then
   for fact in select value from jsonb_array_elements(p_result->'memories') limit 3 loop
    if jsonb_typeof(fact)='string' and char_length(btrim(fact#>>'{}')) between 1 and 160 and (select count(*) from private.companion_memories where user_id=u)<50 then
     insert into private.companion_memories(user_id,body) values(u,btrim(fact#>>'{}')) on conflict do nothing;
    end if;
   end loop;
  end if;
 end if;
 select * into r from private.companion_requests where user_id=u and id=p_request_id;
 return jsonb_build_object('request',private.companion_request_value(r),'wallet',private.community_wallet(u));
end $$;

do $$ declare f record;begin
 for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where (n.nspname='private' and p.proname like 'companion_%') or (n.nspname='public' and p.proname in ('companion_action','companion_finish')) loop
  execute format('revoke all on function %s from public,anon,authenticated',f.signature);
 end loop;
end $$;
grant execute on function public.companion_action(uuid,uuid,text,jsonb,boolean,timestamptz),public.companion_finish(uuid,uuid,uuid,jsonb,text) to service_role;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('companion-photos','companion-photos',false,10485760,array['image/jpeg','image/png','image/webp']),
 ('companion-audio','companion-audio',false,5242880,array['audio/mp4','audio/m4a','audio/x-m4a']) on conflict do nothing;
select cron.schedule('kiko-companion-expiry','* * * * *','select private.companion_reap()');
