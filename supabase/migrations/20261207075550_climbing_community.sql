-- Climbing is the current product. Historical posts keep their original fee/theme.
alter table public.short_videos add column publication_cost integer not null default 10 check(publication_cost in (10,99));
alter table public.short_videos alter column publication_cost set default 99;
alter table public.short_videos add column community_theme text not null default 'legacy' check(community_theme in ('legacy','climbing'));
alter table public.short_videos alter column community_theme set default 'climbing';

create table private.climb_topics(id text primary key check(id ~ '^[a-z][a-z0-9-]{0,47}$'),title text not null,artwork text not null,sort_order integer not null);
insert into private.climb_topics values
 ('outdoor','Outdoor','climb_guide_safety',1),('bouldering','Bouldering','climb_guide_boulder',2),('training','Training','climb_guide_training',3),('first-send','First Send','climb_guide_technique',4);
alter table public.short_videos add column topic_id text references private.climb_topics(id);
create index climb_posts_page on public.short_videos(published_at desc,id desc) where community_theme='climbing' and status='published';
create index climb_topics_page on public.short_videos(topic_id,published_at desc,id desc) where community_theme='climbing' and status='published';

create table private.climb_lessons(
 id text primary key check(id ~ '^[a-z][a-z0-9-]{0,47}$'),category text not null check(category in ('bouldering','technique','training','safety')),
 title text not null,summary text not null,body text not null,artwork text not null,
 video_url text not null check(video_url like 'https://%'),poster_url text, duration_seconds integer not null check(duration_seconds between 1 and 14400),
 credit text not null,source_url text not null,license_url text not null,sort_order integer not null,enabled boolean not null default true);
create table private.climb_progress(
 user_id uuid not null references public.profiles(id) on delete cascade,lesson_id text not null references private.climb_lessons on delete cascade,
 session_id uuid not null,started_at timestamptz not null default clock_timestamp(),updated_at timestamptz not null default clock_timestamp(),
 position integer not null default 0 check(position>=0),watched_seconds double precision not null default 0 check(watched_seconds>=0),completed_at timestamptz,
 primary key(user_id,lesson_id));
create table private.climb_profiles(user_id uuid primary key references public.profiles on delete cascade,age integer check(age between 13 and 120));
do $$ declare t text; begin
 foreach t in array array['climb_topics','climb_lessons','climb_progress','climb_profiles'] loop
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public,anon,authenticated,service_role',t);
 end loop;
end $$;

-- Rewrite only the three known financial statements. Fail the migration if the
-- expected baseline differs; never replace rate limits or check-in rewards.
do $$ declare original text; updated text; begin
 original:=pg_get_functiondef('private.community_action_legacy(uuid,uuid,text,jsonb)'::regprocedure);
 if position('available=available-10,reserved=reserved+10' in original)=0 or position('''reserve'',10,now()' in original)=0 then raise exception 'unexpected_publish_baseline';end if;
 updated:=replace(original,'where user_id=p_user_id)<10','where user_id=p_user_id)<v.publication_cost');
 updated:=replace(updated,'available=available-10,reserved=reserved+10','available=available-v.publication_cost,reserved=reserved+v.publication_cost');
 updated:=replace(updated,'''reserve'',10,now()','''reserve'',v.publication_cost,now()');
 execute updated;
 original:=pg_get_functiondef('public.community_moderate(uuid,text,text)'::regprocedure);
 if position('reserved=reserved-10' in original)=0 or position('''commit'',10,now()' in original)=0 then raise exception 'unexpected_moderation_baseline';end if;
 updated:=replace(original,'reserved=reserved-10','reserved=reserved-v.publication_cost');
 updated:=replace(updated,'''commit'',10,now()','''commit'',v.publication_cost,now()');execute updated;
end $$;
create or replace function private.community_release(a uuid,vid uuid) returns void language plpgsql set search_path='' as $$
declare fee integer;begin
 update public.short_videos set reservation_state='released' where id=vid and user_id=a and reservation_state='reserved' returning publication_cost into fee;
 if found then
 update private.wallets set available=available+fee,reserved=reserved-fee where user_id=a;
 insert into private.diamond_ledger values(a,vid::text||':release','release',fee,now());
 end if;
end $$;

alter function private.community_video(uuid,public.short_videos,boolean) rename to community_video_before_climbing;
create function private.community_video(a uuid,v public.short_videos,with_video boolean default false) returns jsonb language sql stable set search_path='' as $$
 select case when not private.community_visible(a,v) then jsonb_build_object('id',v.id,'available',false) else
 private.community_video_before_climbing(a,v,with_video)||jsonb_build_object('topic_id',v.topic_id,'publication_cost',v.publication_cost,'topic_title',(select title from private.climb_topics where id=v.topic_id)) end;
$$;

create function private.climb_summary(viewer uuid,person uuid) returns jsonb language plpgsql stable set search_path='' as $$
declare posts integer;lessons integer;following integer;fans integer;friends integer;begin
 if not private.social_available(person) or private.community_blocked(viewer,person) then raise exception 'video_unavailable';end if;
 select count(*) into posts from public.short_videos where user_id=person and community_theme='climbing' and status='published';
 select count(*) into lessons from private.climb_progress where user_id=person and completed_at is not null;
 select count(*) into following from public.user_follows where user_id=person and private.social_available(author_id) and not private.community_blocked(person,author_id);
 select count(*) into fans from public.user_follows where author_id=person and private.social_available(user_id) and not private.community_blocked(person,user_id);
 select count(*) into friends from public.user_follows f where f.user_id=person and private.social_available(f.author_id) and not private.community_blocked(person,f.author_id) and exists(select 1 from public.user_follows r where r.user_id=f.author_id and r.author_id=person);
 return jsonb_build_object('climbs',posts,'fans',fans,'following',following,'friends',friends,'lessons_completed',case when viewer=person then lessons else null end,'age',(select age from private.climb_profiles where user_id=person),
 'achievements',jsonb_build_array(
 jsonb_build_object('id','first-send','title','First Send','description','Publish your first climbing post.','earned',posts>=1,'progress',least(posts,1),'target',1),
 jsonb_build_object('id','storyteller','title','Storyteller','description','Publish five climbing posts.','earned',posts>=5,'progress',least(posts,5),'target',5),
 jsonb_build_object('id','keen-learner','title','Keen Learner','description','Complete three tutorial videos.','earned',case when viewer=person then lessons>=3 else false end,'progress',case when viewer=person then least(lessons,3) else 0 end,'target',3),
 jsonb_build_object('id','climb-together','title','Climb Together','description','Follow three climbers.','earned',following>=3,'progress',least(following,3),'target',3)));
end $$;

alter function public.community_action(uuid,uuid,text,jsonb) rename to community_action_before_climbing;
alter function public.community_action_before_climbing(uuid,uuid,text,jsonb) set schema private;
revoke all on function private.community_action_before_climbing(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.community_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;v public.short_videos;old_post public.short_videos;topic text;target uuid;source text;lim integer;ct timestamptz;ci uuid;n integer:=0;items jsonb:='[]';last_time timestamptz;last_id uuid;rowdata record;l private.climb_lessons;progress private.climb_progress;sid uuid;pos integer;stamp timestamptz;elapsed double precision;credited double precision;
begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if p_payload is null or jsonb_typeof(p_payload)<>'object' then raise exception 'invalid_input';end if;
 if p_action='prepare_upload' then
 topic:=p_payload->>'topic_id';
 if topic is not null and not exists(select 1 from private.climb_topics where id=topic) then raise exception 'invalid_input';end if;
 select * into old_post from public.short_videos where id=(p_payload->>'id')::uuid;
 if old_post.id is not null and (old_post.user_id<>p_user_id or old_post.topic_id is distinct from topic) then raise exception 'upload_conflict';end if;
 result:=private.community_action_before_climbing(p_user_id,p_session_id,p_action,p_payload-'topic_id');
 update public.short_videos set topic_id=topic where id=(p_payload->>'id')::uuid and user_id=p_user_id;
 return result;
 elsif p_action='climb_catalog' then
 if p_payload-'action'<>'{}'::jsonb then raise exception 'invalid_input';end if;
 return jsonb_build_object('topics',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'artwork',t.artwork,'post_count',(select count(*) from public.short_videos sv where sv.topic_id=t.id and sv.community_theme='climbing' and sv.status='published' and private.community_visible(p_user_id,sv))) order by t.sort_order),'[]') from private.climb_topics t),
 'lessons',(select coalesce(jsonb_agg(to_jsonb(c)-'enabled'-'sort_order'||jsonb_build_object('completed',exists(select 1 from private.climb_progress p where p.user_id=p_user_id and p.lesson_id=c.id and p.completed_at is not null),'resume_position',coalesce((select position from private.climb_progress p where p.user_id=p_user_id and p.lesson_id=c.id),0),'views',(select count(*) from private.climb_progress p where p.lesson_id=c.id and private.social_available(p.user_id))) order by c.sort_order),'[]') from private.climb_lessons c where enabled));
 elsif p_action='climb_summary' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','author_id')) then raise exception 'invalid_input';end if;
 return private.climb_summary(p_user_id,coalesce((p_payload->>'author_id')::uuid,p_user_id));
 elsif p_action='climb_profile' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','age')) or not p_payload ? 'age' or (p_payload->>'age' is not null and (jsonb_typeof(p_payload->'age')<>'number' or p_payload->>'age' !~ '^[0-9]{1,3}$' or (p_payload->>'age')::integer not between 13 and 120)) then raise exception 'invalid_input';end if;
 insert into private.climb_profiles(user_id,age) values(p_user_id,(p_payload->>'age')::integer) on conflict(user_id) do update set age=excluded.age;
 return private.climb_summary(p_user_id,p_user_id);
 elsif p_action='climb_feed' then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','source','topic_id','author_id','following','cursor','limit')) then raise exception 'invalid_input';end if;
 source:=p_payload->>'source';if source is null or source not in ('feed','mine','saved') then raise exception 'invalid_input';end if;
 topic:=p_payload->>'topic_id';target:=(p_payload->>'author_id')::uuid;lim:=coalesce((p_payload->>'limit')::integer,20);
 if lim not between 1 and 20 or (topic is not null and not exists(select 1 from private.climb_topics where id=topic)) or (target is not null and source<>'feed') then raise exception 'invalid_input';end if;
 if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then
 ct:=(p_payload->'cursor'->>'timestamp')::timestamptz;ci:=(p_payload->'cursor'->>'id')::uuid;if ct is null or ci is null then raise exception 'invalid_input';end if;
 end if;
 for rowdata in select sv.*,case when source='mine' then sv.created_at when source='saved' then s.saved_at else sv.published_at end as sort_time
 from public.short_videos sv left join public.video_saves s on s.video_id=sv.id and s.user_id=p_user_id
 where sv.community_theme='climbing' and private.community_visible(p_user_id,sv)
 and ((source='mine' and sv.user_id=p_user_id) or (source='saved' and s.user_id is not null and sv.status='published') or (source='feed' and sv.status='published'))
 and (topic is null or sv.topic_id=topic) and (target is null or sv.user_id=target)
 and (not coalesce((p_payload->>'following')::boolean,false) or exists(select 1 from public.user_follows f where f.user_id=p_user_id and f.author_id=sv.user_id))
 and (ct is null or (case when source='mine' then sv.created_at when source='saved' then s.saved_at else sv.published_at end,sv.id)<(ct,ci))
 order by sort_time desc,sv.id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;select * into v from public.short_videos where id=rowdata.id;
 items:=items||jsonb_build_array(private.community_video(p_user_id,v));last_time:=rowdata.sort_time;last_id:=v.id;
 end loop;
 return jsonb_build_object('items',items,'next_cursor',case when n>lim then jsonb_build_object('timestamp',last_time,'id',last_id) else null end);
 elsif p_action in ('climb_progress_start','climb_progress') then
 if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','lesson_id','session_id','position')) then raise exception 'invalid_input';end if;
 select * into l from private.climb_lessons where id=p_payload->>'lesson_id' and enabled;
 if l.id is null then raise exception 'video_unavailable';end if;sid:=(p_payload->>'session_id')::uuid;if sid is null then raise exception 'invalid_input';end if;
 stamp:=clock_timestamp();
 if p_action='climb_progress_start' then
 insert into private.climb_progress(user_id,lesson_id,session_id) values(p_user_id,l.id,sid)
 on conflict(user_id,lesson_id) do update set session_id=excluded.session_id,started_at=case when private.climb_progress.session_id=excluded.session_id then private.climb_progress.started_at else stamp end,updated_at=case when private.climb_progress.session_id=excluded.session_id then private.climb_progress.updated_at else stamp end;
 else
 if jsonb_typeof(p_payload->'position') is distinct from 'number' or p_payload->>'position' !~ '^[0-9]{1,5}$' then raise exception 'invalid_input';end if;
 pos:=(p_payload->>'position')::integer;if pos<0 or pos>l.duration_seconds then raise exception 'invalid_input';end if;
 select * into progress from private.climb_progress where user_id=p_user_id and lesson_id=l.id for update;
 if progress.user_id is null or progress.session_id<>sid then raise exception 'upload_conflict';end if;
 elapsed:=greatest(0,extract(epoch from stamp-progress.updated_at));
 credited:=least(greatest(0,pos-progress.position),elapsed+0.25);
 update private.climb_progress set position=pos,watched_seconds=least(l.duration_seconds,watched_seconds+credited),updated_at=stamp,
 completed_at=case when watched_seconds+credited>=l.duration_seconds*0.9 then coalesce(completed_at,stamp) else completed_at end
 where user_id=p_user_id and lesson_id=l.id;
 end if;
 select * into progress from private.climb_progress where user_id=p_user_id and lesson_id=l.id;
 return jsonb_build_object('completed',progress.completed_at is not null,'position',progress.position,'session_id',progress.session_id);
 end if;
 return private.community_action_before_climbing(p_user_id,p_session_id,p_action,p_payload);
exception when invalid_text_representation or numeric_value_out_of_range or datetime_field_overflow then raise exception 'invalid_input';
end $$;
revoke all on function private.climb_summary(uuid,uuid),private.community_video_before_climbing(uuid,public.short_videos,boolean),private.community_video(uuid,public.short_videos,boolean),private.community_release(uuid,uuid) from public,anon,authenticated,service_role;
revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;
