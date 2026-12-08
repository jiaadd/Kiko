-- Real JPEG photo posts reuse the existing post relations and atomic moderation
-- economy. No MP4 placeholder, bucket, client table grant or Storage policy.
do $prerequisites$
declare f oid;
begin
 f:=pg_catalog.to_regprocedure('public.community_action(uuid,uuid,text,jsonb)');
 if f is null or pg_catalog.to_regprocedure('private.community_action_legacy(uuid,uuid,text,jsonb)') is null
  or pg_catalog.to_regprocedure('private.account_deletion_objects(uuid)') is null
  or pg_catalog.to_regprocedure('private.account_deletion_retired(text,text,uuid,text)') is null then
  raise exception 'photo post prerequisites missing';
 end if;
 if pg_catalog.has_function_privilege('anon',f,'EXECUTE') or pg_catalog.has_function_privilege('authenticated',f,'EXECUTE')
  or not pg_catalog.has_function_privilege('service_role',f,'EXECUTE') then raise exception 'photo post unexpected API ACL';end if;
 if not exists(select 1 from storage.buckets where id='kiko-videos' and not public and file_size_limit>=8388608 and 'image/jpeg'=any(allowed_mime_types)) then
  raise exception 'photo post private Storage prerequisite missing';
 end if;
end $prerequisites$;

create function private.community_image_manifest_valid(owner_id uuid,post_id uuid,images jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare image jsonb;ordinal bigint;
begin
 if images is null or jsonb_typeof(images)<>'array' then return false;end if;
 if jsonb_array_length(images) not between 1 and 9 then return false;end if;
 for image,ordinal in select e.value,e.ordinality from jsonb_array_elements(images) with ordinality e(value,ordinality) loop
  if jsonb_typeof(image) is distinct from 'object' then return false;end if;
  if exists(select 1 from jsonb_object_keys(image) k where k not in ('path','bytes','width','height')) then return false;end if;
  if jsonb_typeof(image->'path') is distinct from 'string' or image->>'path' is distinct from owner_id::text||'/'||post_id::text||'/image-'||ordinal::text||'.jpg' then return false;end if;
  if jsonb_typeof(image->'bytes') is distinct from 'number' or jsonb_typeof(image->'width') is distinct from 'number' or jsonb_typeof(image->'height') is distinct from 'number' then return false;end if;
  if (image->>'bytes')::numeric not between 1 and 8388608 or (image->>'bytes')::numeric<>trunc((image->>'bytes')::numeric)
   or (image->>'width')::numeric not between 1 and 8192 or (image->>'width')::numeric<>trunc((image->>'width')::numeric)
   or (image->>'height')::numeric not between 1 and 8192 or (image->>'height')::numeric<>trunc((image->>'height')::numeric) then return false;end if;
 end loop;
 return true;
end $$;

alter table public.short_videos
 add column media_type text not null default 'video' check(media_type in ('video','image')),
 add column image_manifest jsonb not null default '[]'::jsonb,
 alter column video_path drop not null,
 alter column duration_seconds drop not null,
 alter column video_bytes drop not null,
 drop constraint short_videos_cover_bytes_check;
alter table public.short_videos add constraint short_videos_media_manifest_check check (
 (media_type='video' and image_manifest='[]'::jsonb and video_path is not null and duration_seconds is not null and video_bytes is not null and cover_bytes between 1 and 2097152)
 or (media_type='image' and video_path is null and duration_seconds is null and video_bytes is null
  and private.community_image_manifest_valid(user_id,id,image_manifest)
  and cover_path=image_manifest->0->>'path' and cover_bytes=(image_manifest->0->>'bytes')::integer
  and width=(image_manifest->0->>'width')::integer and height=(image_manifest->0->>'height')::integer)
);

-- UUID, owner, media kind, ordered files, dimensions and destination are bound at
-- preparation. Normal caption/status/review transitions remain supported.
create function private.community_media_immutable() returns trigger language plpgsql set search_path='' as $$
begin
 if row(new.id,new.user_id,new.media_type,new.image_manifest,new.video_path,new.cover_path,new.duration_seconds,new.width,new.height,new.video_bytes,new.cover_bytes,new.destination_id)
  is distinct from row(old.id,old.user_id,old.media_type,old.image_manifest,old.video_path,old.cover_path,old.duration_seconds,old.width,old.height,old.video_bytes,old.cover_bytes,old.destination_id) then
  raise exception 'upload_conflict';
 end if;
 return new;
end $$;
create trigger community_media_immutable before update on public.short_videos for each row execute function private.community_media_immutable();

-- The original projection remains the authority for visibility, owner status,
-- counts, profiles and safe rejection reason. Invisible posts stay exact tombstones.
alter function private.community_video(uuid,public.short_videos,boolean) rename to community_video_before_photos;
create function private.community_video(a uuid,v public.short_videos,with_video boolean default false) returns jsonb
language sql stable set search_path='' as $$
 select case when not private.community_visible(a,v) then jsonb_build_object('id',v.id,'available',false) else
 private.community_video_before_photos(a,v,with_video)||jsonb_build_object(
  'media_type',v.media_type,'image_urls','[]'::jsonb,
  'duration_seconds',case when v.media_type='image' then 0::double precision else v.duration_seconds end,
  '_video_path',case when v.media_type='video' and with_video and v.media_ready then v.video_path else null end,
  '_image_paths',case when v.media_type='image' and v.media_ready then
   (select jsonb_agg(image->'path' order by ordinal) from jsonb_array_elements(v.image_manifest) with ordinality x(image,ordinal)) else '[]'::jsonb end)
 end;
$$;

-- Keep the previous public live-session/social lock wrapper intact and closed.
alter function public.community_action(uuid,uuid,text,jsonb) rename to community_action_before_photos;
alter function public.community_action_before_photos(uuid,uuid,text,jsonb) set schema private;
revoke all on function private.community_action_before_photos(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;
create function public.community_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare v public.short_videos;vid uuid;image jsonb;ordinal bigint;images jsonb:='[]'::jsonb;result jsonb;kind text;destination text;
begin
 if not private.social_live(p_user_id,p_session_id) then raise exception 'invalid_session';end if;
 if jsonb_typeof(p_payload) is distinct from 'object' then raise exception 'invalid_input';end if;
 if p_action='prepare_upload' then
  kind:=coalesce(p_payload->>'media_type','video');
  if kind not in ('video','image') or (p_payload ? 'media_type' and jsonb_typeof(p_payload->'media_type') is distinct from 'string') then raise exception 'invalid_input';end if;
  if exists(select 1 from jsonb_object_keys(p_payload) k where k not in ('action','id','caption','destination_id','media_type','images','duration_seconds','width','height','video_bytes','cover_bytes')) then raise exception 'invalid_input';end if;
  if kind='image' then
   if p_payload ?| array['duration_seconds','width','height','video_bytes','cover_bytes']
    or jsonb_typeof(p_payload->'id') is distinct from 'string' or jsonb_typeof(p_payload->'caption') is distinct from 'string'
    or char_length(p_payload->>'caption')>500 or jsonb_typeof(p_payload->'images') is distinct from 'array' then raise exception 'invalid_input';end if;
   if jsonb_array_length(p_payload->'images') not between 1 and 9
    or (p_payload ? 'destination_id' and jsonb_typeof(p_payload->'destination_id') not in ('string','null')) then raise exception 'invalid_input';end if;
   vid:=(p_payload->>'id')::uuid;destination:=nullif(p_payload->>'destination_id','');
   for image,ordinal in select e.value,e.ordinality from jsonb_array_elements(p_payload->'images') with ordinality e(value,ordinality) loop
    if jsonb_typeof(image) is distinct from 'object' then raise exception 'invalid_input';end if;
    if exists(select 1 from jsonb_object_keys(image) k where k not in ('bytes','width','height')) then raise exception 'invalid_input';end if;
    images:=images||jsonb_build_array(image||jsonb_build_object('path',p_user_id::text||'/'||vid::text||'/image-'||ordinal::text||'.jpg'));
   end loop;
   if not private.community_image_manifest_valid(p_user_id,vid,images) then raise exception 'invalid_input';end if;
   -- Reuse the existing live-account/expiry/wallet path. Its wallet row lock is
   -- retained throughout this transaction, before any owned post lock below.
   perform private.community_action_before_photos(p_user_id,p_session_id,'wallet','{}'::jsonb);
   select * into v from public.short_videos where id=vid;
   if found then
    if v.user_id<>p_user_id then raise exception 'forbidden';end if;
    select * into v from public.short_videos where id=vid and user_id=p_user_id for update;
    if v.status<>'draft' or v.media_type<>'image' or v.caption<>p_payload->>'caption' or v.destination_id is distinct from destination or v.image_manifest is distinct from images then raise exception 'upload_conflict';end if;
   else
    if (select count(*) from public.short_videos where user_id=p_user_id and status in ('draft','pending'))>=3
     or (select count(*) from public.short_videos where user_id=p_user_id and created_at>now()-interval '24 hours')>=10 then raise exception 'rate_limited';end if;
    insert into public.short_videos(id,user_id,caption,destination_id,media_type,image_manifest,video_path,cover_path,duration_seconds,width,height,video_bytes,cover_bytes)
    values(vid,p_user_id,p_payload->>'caption',destination,'image',images,null,images->0->>'path',null,(images->0->>'width')::integer,(images->0->>'height')::integer,null,(images->0->>'bytes')::integer) returning * into v;
   end if;
   return jsonb_build_object('id',v.id,'media_type','image','_upload',jsonb_build_object('images',v.image_manifest));
  end if;
  if p_payload ? 'images' then raise exception 'invalid_input';end if;
  -- The old video manifest comparisons contain nullable values after this
  -- migration. Acquire the SAME actor wallet mutex before inspecting kind:
  -- a competing photo preparation may commit while this request waits for it.
  -- No foreign post is locked, and the delegated preparation reuses this lock.
  perform private.community_action_before_photos(p_user_id,p_session_id,'wallet','{}'::jsonb);
  select * into v from public.short_videos where id=(p_payload->>'id')::uuid;
  if found and v.media_type='image' then
   if v.user_id<>p_user_id then raise exception 'forbidden';end if;
   raise exception 'upload_conflict';
  end if;
 end if;
 result:=private.community_action_before_photos(p_user_id,p_session_id,p_action,p_payload-'media_type');
 if p_action in ('upload_manifest','delete_video') then
  select * into v from public.short_videos where id=(p_payload->>'id')::uuid and user_id=p_user_id;
  if v.media_type='image' then
   if p_action='upload_manifest' then result:=result||jsonb_build_object('media_type','image','_upload',jsonb_build_object('images',v.image_manifest));
   else result:=result||jsonb_build_object('_cleanup',(select jsonb_agg(x.image->'path' order by x.ordinal) from jsonb_array_elements(v.image_manifest) with ordinality x(image,ordinal)));end if;
  end if;
 end if;
 return result;
end $$;

-- Existing account deletion discovers every kiko-videos/{owner}/... object,
-- including uncommitted photos and late signed uploads. The deterministic photo
-- paths above keep discovery and the retired-owner sweeper effective without
-- broadening permissions or issuing SQL DELETE against storage.objects.
revoke all on function public.community_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.community_action(uuid,uuid,text,jsonb) to service_role;
revoke all on function private.community_image_manifest_valid(uuid,uuid,jsonb) from public,anon,authenticated,service_role;
revoke all on function private.community_media_immutable() from public,anon,authenticated,service_role;
revoke all on function private.community_video(uuid,public.short_videos,boolean) from public,anon,authenticated,service_role;
revoke all on function private.community_video_before_photos(uuid,public.short_videos,boolean) from public,anon,authenticated,service_role;
