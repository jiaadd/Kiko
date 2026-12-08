-- Extend existing leased Storage cleanup; no direct deletion of Storage metadata.
create or replace function private.account_deletion_retired(bucket text,path text,owner uuid,owner_id text) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.account_erased_media_keys k where
 (owner is not null and k.owner_hash=private.account_deletion_hash(owner::text)) or
 (owner_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(owner_id))) or
 (bucket in ('kiko-social','kiko-videos','companion-audio') and split_part(path,'/',1) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and k.owner_hash=private.account_deletion_hash(lower(split_part(path,'/',1)))))
 or (bucket='companion-audio' and exists(select 1 from private.companion_audio a where a.path=$2 and a.discarded));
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

