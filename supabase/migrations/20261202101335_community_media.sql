-- Community is deliberately API-only. No table grants/policies for client roles.
create table public.destinations (
 id text primary key, country_code text not null check (country_code ~ '^[A-Z]{2}$'),
 country_name text not null, city_name text, label text not null
);
insert into public.destinations values
('US','US','United States',null,'United States'),('US-NYC','US','United States','New York','New York, United States'),
('GB','GB','United Kingdom',null,'United Kingdom'),('GB-LON','GB','United Kingdom','London','London, United Kingdom'),
('FR','FR','France',null,'France'),('FR-PAR','FR','France','Paris','Paris, France'),
('IT','IT','Italy',null,'Italy'),('IT-ROM','IT','Italy','Rome','Rome, Italy'),
('ES','ES','Spain',null,'Spain'),('ES-BCN','ES','Spain','Barcelona','Barcelona, Spain'),
('JP','JP','Japan',null,'Japan'),('JP-TYO','JP','Japan','Tokyo','Tokyo, Japan'),
('KR','KR','South Korea',null,'South Korea'),('KR-SEL','KR','South Korea','Seoul','Seoul, South Korea'),
('TH','TH','Thailand',null,'Thailand'),('TH-BKK','TH','Thailand','Bangkok','Bangkok, Thailand'),
('AU','AU','Australia',null,'Australia'),('AU-SYD','AU','Australia','Sydney','Sydney, Australia'),
('CA','CA','Canada',null,'Canada'),('CA-YVR','CA','Canada','Vancouver','Vancouver, Canada'),
('BR','BR','Brazil',null,'Brazil'),('BR-RIO','BR','Brazil','Rio de Janeiro','Rio de Janeiro, Brazil'),
('ZA','ZA','South Africa',null,'South Africa'),('ZA-CPT','ZA','South Africa','Cape Town','Cape Town, South Africa'),
('SG','SG','Singapore',null,'Singapore'),('SG-SIN','SG','Singapore','Singapore','Singapore, Singapore');
create table public.short_videos (
 id uuid primary key, user_id uuid not null references public.profiles(id) on delete cascade,
 caption text not null check (char_length(caption)<=500), destination_id text references public.destinations(id),
 status text not null default 'draft' check (status in ('draft','pending','published','rejected','failed','deleted','removed')),
 created_at timestamptz not null default now(), published_at timestamptz, expires_at timestamptz not null default (now()+interval '24 hours'),
 video_path text not null unique, cover_path text not null unique, duration_seconds double precision not null check (duration_seconds between 1 and 60),
 width integer not null check(width between 1 and 8192),height integer not null check(height between 1 and 8192),
 video_bytes integer not null check(video_bytes between 1 and 31457280), cover_bytes integer not null check(cover_bytes between 1 and 2097152),
 media_ready boolean not null default false, reservation_state text not null default 'none' check(reservation_state in ('none','reserved','committed','released')),
 rejection_reason text
);
create index videos_feed_idx on public.short_videos(published_at desc,id desc) where status='published';
create index videos_owner_idx on public.short_videos(user_id,created_at desc,id desc);
create index videos_destination_idx on public.short_videos(destination_id,published_at desc,id desc) where status='published';
create table public.video_likes (user_id uuid references public.profiles(id) on delete cascade, video_id uuid references public.short_videos(id) on delete cascade, primary key(user_id,video_id));
create index likes_video_idx on public.video_likes(video_id);
create table public.video_saves (user_id uuid references public.profiles(id) on delete cascade, video_id uuid references public.short_videos(id) on delete cascade, saved_at timestamptz not null default now(), primary key(user_id,video_id));
create index saves_page_idx on public.video_saves(user_id,saved_at desc,video_id desc);
create index saves_video_idx on public.video_saves(video_id);
create table public.user_follows (user_id uuid references public.profiles(id) on delete cascade, author_id uuid references public.profiles(id) on delete cascade, primary key(user_id,author_id),check(user_id<>author_id));
create index follows_author_idx on public.user_follows(author_id);
create table public.user_blocks (user_id uuid references public.profiles(id) on delete cascade, author_id uuid references public.profiles(id) on delete cascade, primary key(user_id,author_id),check(user_id<>author_id));
create index blocks_author_idx on public.user_blocks(author_id,user_id);
create table public.video_comments (id uuid primary key,video_id uuid not null references public.short_videos(id) on delete cascade,user_id uuid not null references public.profiles(id) on delete cascade,body text not null check(char_length(btrim(body)) between 1 and 500),created_at timestamptz not null default now(),deleted_at timestamptz);
create index comments_video_idx on public.video_comments(video_id,created_at desc,id desc) where deleted_at is null;
create index comments_owner_idx on public.video_comments(user_id);
create table public.content_reports (id uuid primary key,video_id uuid not null references public.short_videos(id) on delete cascade,user_id uuid not null references public.profiles(id) on delete cascade,reason text not null check(reason in ('spam','nudity','violence','harassment','misinformation','other')),details text check(char_length(details)<=1000),status text not null default 'pending' check(status in ('pending','reviewing','resolved','dismissed')),created_at timestamptz not null default now());
create index reports_video_idx on public.content_reports(video_id);
create index reports_owner_idx on public.content_reports(user_id,created_at);
create table private.wallets (user_id uuid primary key references public.profiles(id) on delete cascade,available integer not null default 0 check(available>=0),reserved integer not null default 0 check(reserved>=0),last_checkin date,checkin_day integer not null default 0 check(checkin_day between 0 and 7));
create table private.diamond_ledger (user_id uuid references public.profiles(id) on delete cascade,event_key text not null,kind text not null check(kind in ('checkin','reserve','commit','release')),amount integer not null check(amount>0),created_at timestamptz not null default now(),primary key(user_id,event_key));
create table private.checkins (user_id uuid references public.profiles(id) on delete cascade,claim_date date not null,day integer not null check(day between 1 and 7),reward integer not null,primary key(user_id,claim_date));
do $$ declare t text; begin
 foreach t in array array['destinations','short_videos','video_likes','video_saves','user_follows','user_blocks','video_comments','content_reports'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public, anon, authenticated',t);
 execute format('grant all on public.%I to service_role',t);
 end loop;
 foreach t in array array['wallets','diamond_ledger','checkins'] loop
 execute format('alter table private.%I enable row level security',t);
 execute format('revoke all on private.%I from public, anon, authenticated',t);
 end loop;
end $$;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('kiko-videos','kiko-videos',false,31457280,array['video/mp4','image/jpeg']);
-- Existing owner-only profiles policy is intentionally untouched.
create function private.community_blocked(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from public.user_blocks where (user_id=a and author_id=b) or (user_id=b and author_id=a));
$$;
create function private.community_visible(a uuid,v public.short_videos) returns boolean language sql stable set search_path='' as $$
 select (v.status='published' or (v.user_id=a and v.status in ('draft','pending','rejected','failed'))) and not private.community_blocked(a,v.user_id);
$$;
create function private.community_author(a uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',id,'display_name',display_name,'avatar_url',avatar_url) from public.profiles where id=a;
$$;
create function private.community_video(a uuid,v public.short_videos,with_video boolean default false) returns jsonb language sql stable set search_path='' as $$
 select case when not private.community_visible(a,v) then jsonb_build_object('id',v.id,'available',false) else
 jsonb_build_object('id',v.id,'available',true,'caption',v.caption,'author',private.community_author(v.user_id),
 'destination',(select to_jsonb(d) from public.destinations d where d.id=v.destination_id),'status',v.status,'created_at',v.created_at,'published_at',v.published_at,
 'like_count',(select count(*) from public.video_likes l where l.video_id=v.id and not private.community_blocked(a,l.user_id)),
 'comment_count',(select count(*) from public.video_comments c where c.video_id=v.id and c.deleted_at is null and not private.community_blocked(a,c.user_id)),
 'is_liked',exists(select 1 from public.video_likes where user_id=a and video_id=v.id),
 'is_saved',exists(select 1 from public.video_saves where user_id=a and video_id=v.id),
 'is_following',exists(select 1 from public.user_follows where user_id=a and author_id=v.user_id),'is_owner',v.user_id=a,
 'cover_url',null,'video_url',null,'duration_seconds',v.duration_seconds,
 '_cover_path',case when v.media_ready then v.cover_path else null end,
 '_video_path',case when with_video and v.media_ready then v.video_path else null end,
 'rejection_reason',case when v.user_id=a then v.rejection_reason else null end) end;
$$;
create function private.community_comment(a uuid,c public.video_comments) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',c.id,'video_id',c.video_id,'author',private.community_author(c.user_id),'body',c.body,'created_at',c.created_at,'is_owner',a=c.user_id);
$$;
create function private.community_wallet(a uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('available',available,'reserved',reserved,'claimed_today',coalesce(last_checkin=(now() at time zone 'UTC')::date,false),
 'next_day',case when last_checkin in ((now() at time zone 'UTC')::date,(now() at time zone 'UTC')::date-1) and checkin_day<7 then checkin_day+1 else 1 end,
 'next_reward',(array[10,10,10,10,15,20,25])[case when last_checkin in ((now() at time zone 'UTC')::date,(now() at time zone 'UTC')::date-1) and checkin_day<7 then checkin_day+1 else 1 end]) from private.wallets where user_id=a;
$$;
-- Caller always holds wallet before video locks; all economy transitions use the same order.
create function private.community_release(a uuid,vid uuid) returns void language plpgsql set search_path='' as $$
begin
 update public.short_videos set reservation_state='released' where id=vid and user_id=a and reservation_state='reserved';
 if found then
 update private.wallets set available=available+10,reserved=reserved-10 where user_id=a;
 insert into private.diamond_ledger values(a,vid::text||':release','release',10,now());
 end if;
end $$;
create function public.community_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 v public.short_videos; c public.video_comments; r public.content_reports; w private.wallets;
 vid uuid; target uuid; lim integer:=20; ct timestamptz; ci uuid;
 result jsonb; items jsonb:='[]'; last_time timestamptz; last_id uuid; n integer:=0; rowdata record;
 today date:=(now() at time zone 'UTC')::date; daynum integer; reward integer; manifest jsonb;
begin
 if not exists(select 1 from auth.users u join auth.sessions s on s.user_id=u.id where u.id=p_user_id and s.id=p_session_id and (s.not_after is null or s.not_after>now()) and (u.banned_until is null or u.banned_until<=now())) then raise exception 'invalid_session' using errcode='P0001'; end if;
 insert into private.wallets(user_id) values(p_user_id) on conflict do nothing;
 select * into w from private.wallets where user_id=p_user_id for update;
 for v in select * from public.short_videos where user_id=p_user_id and status in ('draft','pending') and expires_at<now() order by id for update loop
 perform private.community_release(p_user_id,v.id);
 update public.short_videos set status='failed',rejection_reason='Upload or review expired. Please try again.' where id=v.id;
 end loop;
 if p_payload ? 'limit' then lim:=(p_payload->>'limit')::integer; end if;
 if lim not between 1 and 20 then raise exception 'invalid_input'; end if;
 if p_payload->'cursor' is not null and p_payload->'cursor'<>'null'::jsonb then ct:=(p_payload->'cursor'->>'timestamp')::timestamptz; ci:=(p_payload->'cursor'->>'id')::uuid; if ct is null or ci is null then raise exception 'invalid_input'; end if; end if;
 if p_action='destinations' then return jsonb_build_object('items',(select jsonb_agg(to_jsonb(d) order by country_name,city_name nulls first) from public.destinations d));
 elsif p_action in ('wallet','checkin') then
 if p_action='checkin' and w.last_checkin is distinct from today then
 daynum:=case when w.last_checkin=today-1 and w.checkin_day<7 then w.checkin_day+1 else 1 end; reward:=(array[10,10,10,10,15,20,25])[daynum];
 insert into private.checkins values(p_user_id,today,daynum,reward);
 insert into private.diamond_ledger values(p_user_id,'checkin:'||today::text,'checkin',reward,now());
 update private.wallets set available=available+reward,last_checkin=today,checkin_day=daynum where user_id=p_user_id;
 end if;
 return private.community_wallet(p_user_id)||case when reward is null then '{}'::jsonb else jsonb_build_object('reward',reward) end;
 elsif p_action in ('feed','mine','saved') then
 if char_length(coalesce(p_payload->>'query',''))>100 then raise exception 'invalid_input'; end if;
 for rowdata in
 select sv.*,case when p_action='mine' then sv.created_at when p_action='saved' then s.saved_at else sv.published_at end as sort_time
 from public.short_videos sv
 left join public.video_saves s on s.video_id=sv.id and s.user_id=p_user_id
 left join public.destinations d on d.id=sv.destination_id
 join public.profiles a on a.id=sv.user_id
 where ((p_action='saved' and s.user_id is not null) or (p_action='mine' and sv.user_id=p_user_id and sv.status not in ('deleted','removed')) or (p_action='feed' and sv.status='published' and private.community_visible(p_user_id,sv)))
 and (p_action<>'feed' or (
 (coalesce(p_payload->>'query','')='' or sv.caption ilike '%'||(p_payload->>'query')||'%' or d.label ilike '%'||(p_payload->>'query')||'%' or a.display_name ilike '%'||(p_payload->>'query')||'%')
 and (coalesce(p_payload->>'country_code','')='' or d.country_code=p_payload->>'country_code')
 and (coalesce(p_payload->>'destination_id','')='' or sv.destination_id=p_payload->>'destination_id')
 and (not coalesce((p_payload->>'following')::boolean,false) or exists(select 1 from public.user_follows where user_id=p_user_id and author_id=sv.user_id))))
 and (ct is null or (case when p_action='mine' then sv.created_at when p_action='saved' then s.saved_at else sv.published_at end,sv.id)<(ct,ci))
 order by sort_time desc,sv.id desc limit lim+1
 loop
 n:=n+1; if n>lim then exit; end if;
 select * into v from public.short_videos where id=rowdata.id;
 items:=items||jsonb_build_array(private.community_video(p_user_id,v));last_time:=rowdata.sort_time;last_id:=v.id;
 end loop;
 return jsonb_build_object('items',items,'next_cursor',case when n>lim then jsonb_build_object('timestamp',last_time,'id',last_id) else null end);
 elsif p_action in ('follow','block') then
 target:=(p_payload->>'author_id')::uuid;
 if target=p_user_id or target is null then raise exception 'invalid_input'; end if;
 if not exists(select 1 from public.profiles where id=target) then raise exception 'video_unavailable'; end if;
 if p_action='follow' then
 if private.community_blocked(p_user_id,target) then raise exception 'forbidden'; end if;
 if (p_payload->>'value')::boolean then insert into public.user_follows values(p_user_id,target) on conflict do nothing; else delete from public.user_follows where user_id=p_user_id and author_id=target; end if;
 return jsonb_build_object('following',(p_payload->>'value')::boolean);
 else
 if (p_payload->>'value')::boolean then insert into public.user_blocks values(p_user_id,target) on conflict do nothing; delete from public.user_follows where (user_id=p_user_id and author_id=target) or (user_id=target and author_id=p_user_id); else delete from public.user_blocks where user_id=p_user_id and author_id=target; end if;
 return jsonb_build_object('ok',true);
 end if;
 elsif p_action='delete_comment' then
 select * into c from public.video_comments where id=(p_payload->>'comment_id')::uuid for update;
 if not found then raise exception 'video_unavailable'; end if;
 if c.user_id<>p_user_id then raise exception 'forbidden'; end if;
 update public.video_comments set deleted_at=coalesce(deleted_at,now()) where id=c.id;
 return jsonb_build_object('ok',true);
 elsif p_action='prepare_upload' then
 vid:=(p_payload->>'id')::uuid;
 manifest:=jsonb_build_object('duration_seconds',(p_payload->>'duration_seconds')::double precision,'width',(p_payload->>'width')::integer,'height',(p_payload->>'height')::integer,'video_bytes',(p_payload->>'video_bytes')::integer,'cover_bytes',(p_payload->>'cover_bytes')::integer,'destination_id',nullif(p_payload->>'destination_id',''));
 if vid is null or p_payload->>'caption' is null or char_length(p_payload->>'caption')>500 or not (manifest->>'duration_seconds')::double precision between 1 and 60 or not (manifest->>'width')::integer between 1 and 8192 or not (manifest->>'height')::integer between 1 and 8192 or not (manifest->>'video_bytes')::integer between 1 and 31457280 or not (manifest->>'cover_bytes')::integer between 1 and 2097152 then raise exception 'invalid_input'; end if;
 -- Inspect collision ownership without ever locking a foreign video.
 select * into v from public.short_videos where id=vid;
 if found then
 if v.user_id<>p_user_id then raise exception 'forbidden'; end if;
 select * into v from public.short_videos where id=vid and user_id=p_user_id for update;
 if v.status<>'draft' or v.caption<>p_payload->>'caption' or (to_jsonb(v)->'destination_id') is distinct from manifest->'destination_id' or v.duration_seconds<>(manifest->>'duration_seconds')::double precision or v.width<>(manifest->>'width')::integer or v.height<>(manifest->>'height')::integer or v.video_bytes<>(manifest->>'video_bytes')::integer or v.cover_bytes<>(manifest->>'cover_bytes')::integer then raise exception 'upload_conflict'; end if;
 else
 if (select count(*) from public.short_videos where user_id=p_user_id and status in ('draft','pending'))>=3 or (select count(*) from public.short_videos where user_id=p_user_id and created_at>now()-interval '24 hours')>=10 then raise exception 'rate_limited'; end if;
 insert into public.short_videos(id,user_id,caption,destination_id,video_path,cover_path,duration_seconds,width,height,video_bytes,cover_bytes)
 values(vid,p_user_id,p_payload->>'caption',nullif(p_payload->>'destination_id',''),p_user_id::text||'/'||vid::text||'/video.mp4',p_user_id::text||'/'||vid::text||'/cover.jpg',(manifest->>'duration_seconds')::double precision,(manifest->>'width')::integer,(manifest->>'height')::integer,(manifest->>'video_bytes')::integer,(manifest->>'cover_bytes')::integer) returning * into v;
 end if;
 return jsonb_build_object('id',v.id,'_upload',jsonb_build_object('video_path',v.video_path,'cover_path',v.cover_path,'video_bytes',v.video_bytes,'cover_bytes',v.cover_bytes));
 end if;
 vid:=(p_payload->>'id')::uuid;
 -- Expiry already holds owned rows. Initial target inspection never locks
 -- a foreign draft/pending row; mutation locks below are published-only.
 select * into v from public.short_videos where id=vid;
 if not found then raise exception 'video_unavailable'; end if;
 if p_action in ('edit_caption','delete_video','upload_manifest','submit') then
 if v.user_id<>p_user_id then raise exception 'forbidden'; end if;
 if p_action in ('edit_caption','delete_video','submit') then
 select * into v from public.short_videos where id=vid and user_id=p_user_id for update;
 end if;
 else
 -- Own unavailable saves can always be removed without exposing the video.
 if p_action='save' and p_payload->>'value'='false' then delete from public.video_saves where user_id=p_user_id and video_id=v.id;return jsonb_build_object('video',private.community_video(p_user_id,v));end if;
 -- Foreign writes must serialize with owner deletion/moderation. FOR SHARE
 -- conflicts with status updates (KEY SHARE would not). The predicate excludes
 -- draft/pending rows before locking, preserving the expiry no-cycle boundary.
 -- Under READ COMMITTED a wait rechecks the status against the updated row.
 if v.user_id<>p_user_id and (p_action in ('like','create_comment','report') or (p_action='save' and p_payload->>'value'='true')) then
 select * into v from public.short_videos where id=vid and status='published' for share;
 if not found then raise exception 'video_unavailable'; end if;
 end if;
 if not private.community_visible(p_user_id,v) then raise exception 'video_unavailable'; end if;
 end if;
 if p_action='detail' then return jsonb_build_object('video',private.community_video(p_user_id,v,true));
 elsif p_action in ('like','save') then
 if p_action='like' then
 if (p_payload->>'value')::boolean then insert into public.video_likes values(p_user_id,v.id) on conflict do nothing; else delete from public.video_likes where user_id=p_user_id and video_id=v.id; end if;
 else
 insert into public.video_saves(user_id,video_id) values(p_user_id,v.id) on conflict do nothing;
 end if;
 return jsonb_build_object('video',private.community_video(p_user_id,v));
 elsif p_action='comments' then
 for c in select * from public.video_comments where video_id=v.id and deleted_at is null and not private.community_blocked(p_user_id,user_id) and (ct is null or (created_at,id)<(ct,ci)) order by created_at desc,id desc limit lim+1 loop
 n:=n+1;if n>lim then exit;end if;items:=items||jsonb_build_array(private.community_comment(p_user_id,c));last_time:=c.created_at;last_id:=c.id;
 end loop;
 return jsonb_build_object('items',items,'next_cursor',case when n>lim then jsonb_build_object('timestamp',last_time,'id',last_id) else null end);
 elsif p_action='create_comment' then
 if char_length(btrim(coalesce(p_payload->>'body',''))) not between 1 and 500 then raise exception 'invalid_input'; end if;
 select * into c from public.video_comments where id=(p_payload->>'comment_id')::uuid;
 if found then if c.user_id<>p_user_id or c.video_id<>v.id or c.body<>p_payload->>'body' or c.deleted_at is not null then raise exception 'invalid_input';end if;
 else
 if (select count(*) from public.video_comments where user_id=p_user_id and created_at>now()-interval '1 minute')>=10 then raise exception 'rate_limited';end if;
 insert into public.video_comments(id,video_id,user_id,body) values((p_payload->>'comment_id')::uuid,v.id,p_user_id,p_payload->>'body') returning * into c;
 end if;
 return jsonb_build_object('comment',private.community_comment(p_user_id,c));
 elsif p_action='report' then
 if v.user_id=p_user_id then raise exception 'invalid_input';end if;
 select * into r from public.content_reports where id=(p_payload->>'report_id')::uuid;
 if found then if r.user_id<>p_user_id or r.video_id<>v.id or r.reason<>p_payload->>'reason' or r.details is distinct from p_payload->>'details' then raise exception 'invalid_input';end if;
 else
 if (select count(*) from public.content_reports where user_id=p_user_id and created_at>now()-interval '1 day')>=20 then raise exception 'rate_limited';end if;
 insert into public.content_reports(id,video_id,user_id,reason,details) values((p_payload->>'report_id')::uuid,v.id,p_user_id,p_payload->>'reason',p_payload->>'details');
 end if;
 return jsonb_build_object('ok',true);
 elsif p_action='edit_caption' then
 if v.status in ('deleted','removed') or p_payload->>'caption' is null or char_length(p_payload->>'caption')>500 then raise exception 'invalid_input';end if;
 update public.short_videos set caption=p_payload->>'caption' where id=v.id returning * into v;
 return jsonb_build_object('video',private.community_video(p_user_id,v));
 elsif p_action='delete_video' then
 perform private.community_release(p_user_id,v.id);
 update public.short_videos set status='deleted' where id=v.id;
 return jsonb_build_object('ok',true,'_cleanup',jsonb_build_array(v.video_path,v.cover_path));
 elsif p_action='upload_manifest' then
 if v.status not in ('draft','pending','published') then raise exception 'upload_conflict';end if;
 return jsonb_build_object('id',v.id,'status',v.status,'_upload',jsonb_build_object('video_path',v.video_path,'cover_path',v.cover_path,'video_bytes',v.video_bytes,'cover_bytes',v.cover_bytes));
 elsif p_action='submit' then
 if v.status not in ('pending','published') then
 if v.status<>'draft' then raise exception 'upload_conflict';end if;
 -- Only Edge may send this server-derived attestation; clients cannot invoke this RPC.
 if p_payload->>'_media_validated'<>'true' or coalesce(p_payload->>'_media_validated','')='' then raise exception 'upload_incomplete';end if;
 if (select available from private.wallets where user_id=p_user_id)<10 then raise exception 'insufficient_balance';end if;
 update private.wallets set available=available-10,reserved=reserved+10 where user_id=p_user_id;
 insert into private.diamond_ledger values(p_user_id,v.id::text||':reserve','reserve',10,now());
 update public.short_videos set status='pending',media_ready=true,reservation_state='reserved',expires_at=now()+interval '7 days' where id=v.id returning * into v;
 end if;
 return jsonb_build_object('video',private.community_video(p_user_id,v),'wallet',private.community_wallet(p_user_id));
 end if;
 raise exception 'invalid_action';
end $$;
revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;
create function public.community_moderate(p_id uuid,p_decision text,p_reason text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare v public.short_videos; owner_id uuid;
begin
 select user_id into owner_id from public.short_videos where id=p_id;
 if owner_id is null then raise exception 'video_unavailable';end if;
 perform 1 from private.wallets where user_id=owner_id for update;
 select * into v from public.short_videos where id=p_id for update;
 if p_decision='approve' then
 if v.status='published' then return jsonb_build_object('ok',true);end if;
 if v.status<>'pending' or v.reservation_state<>'reserved' then raise exception 'upload_conflict';end if;
 update private.wallets set reserved=reserved-10 where user_id=owner_id;
 insert into private.diamond_ledger values(owner_id,p_id::text||':commit','commit',10,now());
 update public.short_videos set status='published',published_at=now(),reservation_state='committed' where id=p_id;
 elsif p_decision='reject' then
 if v.status='rejected' then return jsonb_build_object('ok',true);end if;
 if v.status<>'pending' then raise exception 'upload_conflict';end if;
 perform private.community_release(owner_id,p_id);
 update public.short_videos set status='rejected',rejection_reason=left(coalesce(p_reason,'This video could not be approved.'),200) where id=p_id;
 elsif p_decision='remove' then
 if v.status not in ('published','removed') then raise exception 'upload_conflict';end if;
 update public.short_videos set status='removed' where id=p_id;
 else raise exception 'invalid_action';end if;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.community_moderate(uuid,text,text) from public,anon,authenticated;
grant execute on function public.community_moderate(uuid,text,text) to service_role;
-- Helpers are reachable only inside the privileged API, including from service clients.
revoke all on all functions in schema private from public,anon,authenticated;
