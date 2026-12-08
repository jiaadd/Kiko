create or replace function public.companion_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}',p_provider_ready boolean default false,p_token_expires timestamptz default null)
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
  update private.companion_settings set role_id=coalesce(changes->>'role_id',role_id),display_name=coalesce(changes->>'display_name',display_name),time_zone=coalesce(changes->>'time_zone',time_zone),appearance=coalesce(changes->>'appearance',appearance),personality=coalesce(changes->'personality',personality),memory_enabled=coalesce((changes->>'memory_enabled')::boolean,memory_enabled),context_version=context_version+case when cv then 1 else 0 end,memory_version=memory_version+case when changes?'memory_enabled' then 1 else 0 end,updated_at=clock_timestamp() where user_id=u returning * into s;
  perform private.companion_expire(u);return jsonb_build_object('settings',to_jsonb(s)-'user_id');
 elsif p_action in ('memories','delete_memory','clear_memories') then
  if p_action<>'memories' then
   if p_action='clear_memories' then delete from private.companion_memories where user_id=u;
   else delete from private.companion_memories where user_id=u and id=(p_payload->>'memory_id')::uuid;end if;
   update private.companion_settings set context_version=context_version+1,memory_version=memory_version+1 where user_id=u returning * into s;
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
  select coalesce(jsonb_agg(to_jsonb(x)-'user_id'-'deleted_at' order by created_at desc,id desc),'[]') into items from (select * from private.companion_conversations where user_id=u and deleted_at is null order by created_at desc,id desc limit 100)x;
  return jsonb_build_object('items',items);
 elsif p_action='history' then
  cid:=(p_payload->>'conversation_id')::uuid;
  if not exists(select 1 from private.companion_conversations where user_id=u and id=cid and deleted_at is null) then raise exception 'not_found';end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'conversation_id',e.conversation_id,'kind',e.kind,'role_id',e.role_id,'question',e.question,'answer',e.answer,'audio_duration',e.audio_duration,'_audio_path',e.audio_path,'created_at',e.created_at,'photo',case when e.photo_id is not null then private.companion_photo_value(u,photo_entry_source) end) order by e.created_at,e.id),'[]') into items
  from (select * from private.companion_entries x where x.user_id=u and x.conversation_id=cid and (not(p_payload?'before') or (x.created_at,x.id)<(select created_at,id from private.companion_entries where user_id=u and conversation_id=cid and id=(p_payload->>'before')::uuid)) order by created_at desc,id desc limit 50)e left join private.companion_photos photo_entry_source on photo_entry_source.id=e.photo_id;
  return jsonb_build_object('items',items);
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
  select jsonb_build_object('role',(select to_jsonb(x)-'active'-'sort_order' from private.companion_roles x where id=s.role_id),'settings',jsonb_build_object('display_name',s.display_name,'time_zone',s.time_zone,'personality',s.personality,'memory_enabled',s.memory_enabled),'memories',case when s.memory_enabled then (select coalesce(jsonb_agg(body),'[]') from (select body from private.companion_memories where user_id=u order by created_at desc limit 20)m) else '[]'::jsonb end,'history',(select coalesce(jsonb_agg(jsonb_build_object('question',question,'answer',answer) order by created_at),'[]') from (select question,answer,created_at from private.companion_entries where user_id=u and conversation_id=cid and kind='reply' order by created_at desc limit 6)e)) into ctx;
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
-- Extend existing leased Storage cleanup; no direct deletion of Storage metadata.
create or replace function private.account_deletion_retired(bucket text,path text,owner uuid,owner_id text) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.account_erased_media_keys k where
 (owner is not null and k.owner_hash=private.account_deletion_hash(owner::text)) or
 (owner_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(owner_id))) or
 (bucket in ('kiko-social','kiko-videos','companion-audio') and split_part(path,'/',1) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(split_part(path,'/',1)))))
 or (bucket='companion-audio' and exists(select 1 from private.companion_audio a where a.path=path and a.discarded));
$$;
create or replace function private.account_deletion_objects(u uuid) returns table(bucket_id text,name text) language sql stable set search_path='' as $$
 select o.bucket_id,o.name from storage.objects o where o.owner=u or lower(o.owner_id)=u::text or (o.bucket_id in ('kiko-social','kiko-videos','companion-audio') and lower(split_part(o.name,'/',1))=u::text);
$$;
create or replace function private.account_deletion_storage_safe() returns boolean language sql stable set search_path='' as $$
 select (select count(*)=4 from storage.buckets where id in ('kiko-social','kiko-videos','companion-audio','companion-photos') and type::text='STANDARD' and versioning_status='DISABLED' and not public)
 and not exists(select 1 from storage.buckets where type::text<>'STANDARD' or versioning_status is distinct from 'DISABLED')
 and not exists(select 1 from storage.objects where is_versioned or is_delete_marker or archived_at is not null)
 and not exists(select 1 from storage.s3_multipart_uploads);
$$;
create or replace function private.companion_reap() returns void language plpgsql security definer set search_path='' as $$
declare u uuid;begin
 for u in select user_id from private.companion_requests where status='pending' and expires_at<=clock_timestamp() order by expires_at limit 100 loop perform private.companion_expire(u);end loop;
 delete from private.companion_quotes where expires_at<clock_timestamp()-interval '1 day';
 update private.companion_audio set discarded=true where not attached and created_at<clock_timestamp()-interval '3 hours';
 insert into private.account_deletion_media(object_id,bucket_id,name)
 select o.id,o.bucket_id,o.name from storage.objects o join private.companion_audio a on a.path=o.name where o.bucket_id='companion-audio' and a.discarded on conflict do nothing;
 -- Keep discarded path records while an old signed upload could still arrive.
 delete from private.companion_audio a where a.discarded and a.created_at<clock_timestamp()-interval '7 days' and not exists(select 1 from storage.objects o where o.bucket_id='companion-audio' and o.name=a.path);
end $$;
revoke all on function private.companion_reap(),private.account_deletion_retired(text,text,uuid,text),private.account_deletion_objects(uuid),private.account_deletion_storage_safe() from public,anon,authenticated,service_role;

