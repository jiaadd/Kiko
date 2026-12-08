-- SOURCE ONLY, UNEXECUTED. Use isolated rollback fixtures with three EXISTING users/sessions.
-- Set kiko.test.a/b/c and kiko.test.sa/sb/sc to UUIDs before executing locally.
-- Never create accounts or execute this fixture on the company database.
begin;
do $$
declare a uuid:=current_setting('kiko.test.a')::uuid;b uuid:=current_setting('kiko.test.b')::uuid;c uuid:=current_setting('kiko.test.c')::uuid;
 sa uuid:=current_setting('kiko.test.sa')::uuid;sb uuid:=current_setting('kiko.test.sb')::uuid;sc uuid:=current_setting('kiko.test.sc')::uuid;
 cid uuid;cid2 uuid;mid uuid:=gen_random_uuid();reply jsonb;changed boolean:=false;t timestamptz;rid uuid;
begin
 cid:=(public.social_action(a,sa,'conversation_open',jsonb_build_object('author_id',b))->'conversation'->>'id')::uuid;
 cid2:=(public.social_action(b,sb,'conversation_open',jsonb_build_object('author_id',a))->'conversation'->>'id')::uuid;
 if cid<>cid2 then raise exception 'Pair uniqueness failed';end if;
 begin perform public.social_action(c,sc,'messages',jsonb_build_object('conversation_id',cid));raise exception 'Membership bypass';exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;end;
 reply:=public.social_action(a,sa,'send_message',jsonb_build_object('conversation_id',cid,'id',mid,'body','Regression text'));
 perform public.social_action(a,sa,'send_message',jsonb_build_object('conversation_id',cid,'id',mid,'body','Regression text'));
 if (select count(*) from public.social_messages where id=mid)<>1 then raise exception 'Duplicate retry';end if;
 begin perform public.social_action(a,sa,'send_message',jsonb_build_object('conversation_id',cid,'id',mid,'body','Changed text'));raise exception 'Immutable bypass';exception when raise_exception then if sqlerrm<>'immutable_conflict' then raise;end if;end;
 perform public.social_action(b,sb,'message_read',jsonb_build_object('conversation_id',cid,'message_id',mid));
 select read_time,read_id into t,rid from private.social_reads where conversation_id=cid and user_id=b;
 perform public.social_action(b,sb,'message_read',jsonb_build_object('conversation_id',cid,'message_id',mid));
 if not exists(select 1 from private.social_reads where conversation_id=cid and user_id=b and read_time=t and read_id=rid) then raise exception 'Read position moved';end if;
 begin perform public.social_action(b,sb,'message_read',jsonb_build_object('conversation_id',cid,'message_id',gen_random_uuid()));raise exception 'Foreign read accepted';exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;end;
 -- Reservation immutability is checked before any real upload (no Storage write here).
 mid:=gen_random_uuid();
 reply:=public.social_action(a,sa,'message_prepare',jsonb_build_object('conversation_id',cid,'id',mid,'body','Image','_image_hash',repeat('a',64)));
 if reply->>'_upload_path'<>a::text||'/message/'||mid::text||'.jpg' then raise exception 'Client-selectable path';end if;
 begin perform public.social_action(a,sa,'message_prepare',jsonb_build_object('conversation_id',cid,'id',mid,'body','Image','_image_hash',repeat('b',64)));raise exception 'Image mutation accepted';exception when raise_exception then if sqlerrm<>'immutable_conflict' then raise;end if;end;
 -- A newer read cannot be moved backwards by an older request.
 mid:=gen_random_uuid();perform public.social_action(a,sa,'send_message',jsonb_build_object('conversation_id',cid,'id',mid,'body','Newer'));
 perform public.social_action(b,sb,'message_read',jsonb_build_object('conversation_id',cid,'message_id',mid));
 perform public.social_action(b,sb,'message_read',jsonb_build_object('conversation_id',cid,'message_id',rid));
 if (select read_id from private.social_reads where conversation_id=cid and user_id=b)<>mid then raise exception 'Read regression';end if;
 perform public.social_action(a,sa,'follow',jsonb_build_object('author_id',b,'value',true));
 perform public.community_action(b,sb,'block',jsonb_build_object('author_id',a,'value',true));
 if exists(select 1 from public.user_follows where (user_id=a and author_id=b) or (user_id=b and author_id=a)) then raise exception 'Block retained follows';end if;
 begin perform public.social_action(a,sa,'send_message',jsonb_build_object('conversation_id',cid,'id',gen_random_uuid(),'body','Blocked'));raise exception 'Blocked send accepted';exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;end;
 reply:=private.social_conversation(a,(select x from public.social_conversations x where id=cid));
 if reply->'peer'<>'null'::jsonb or reply->'last_message'<>'null'::jsonb or reply->>'available'<>'false' then raise exception 'Blocked preview disclosure';end if;
 perform public.social_action(b,sb,'block',jsonb_build_object('author_id',a,'value',false));
 if exists(select 1 from public.user_follows where user_id=a and author_id=b) then raise exception 'Unblock restored follow';end if;
end $$;
rollback;
-- Required separate-session concurrency scenarios before a future runtime acceptance:
-- A blocks B / B blocks A concurrently; A follow B / B block A; A sends / B blocks;
-- same sender+message UUID differing JPEG bytes concurrent; response-loss same bytes retry;
-- read newer then older cursor; foreign/expired/revoked session; social_events SELECT recipient
-- and invalid session under SET LOCAL ROLE authenticated; no grants for other social tables.

-- Round 1 source-only checks: existing owner column UPDATE must survive its AFTER trigger.
begin;
select set_config('request.jwt.claims',jsonb_build_object('sub',current_setting('kiko.test.a'),'role','authenticated','session_id',current_setting('kiko.test.sa'))::text,true);
set local role authenticated;
update public.profiles set display_name='Permission regression' where id=current_setting('kiko.test.a')::uuid;
do $$ begin
 begin update public.profiles set avatar_url='social:forged' where id=current_setting('kiko.test.a')::uuid;raise exception 'Avatar grant leaked';exception when insufficient_privilege then null;end;
 begin update public.profiles set cover_url='social:forged' where id=current_setting('kiko.test.a')::uuid;raise exception 'Cover grant leaked';exception when insufficient_privilege then null;end;
 begin insert into public.social_events(user_id,kind) values(current_setting('kiko.test.a')::uuid,'profile');raise exception 'Event write grant leaked';exception when insufficient_privilege then null;end;
 begin perform private.social_hint(current_setting('kiko.test.a')::uuid,'profile');raise exception 'Hint execute grant leaked';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if not exists(select 1 from public.profiles where id=current_setting('kiko.test.a')::uuid and display_name='Permission regression') then raise exception 'Account name update failed';end if;
 if not exists(select 1 from public.social_events where user_id=current_setting('kiko.test.a')::uuid and kind='profile') then raise exception 'Profile trigger emitted no hint';end if;
end $$;
rollback;

-- SOURCE ONLY: target ban is changed only inside an isolated disposable rollback fixture.
-- Optional kiko.test.video_b is an EXISTING published B video, for community-detail coverage.
begin;
do $$
declare a uuid:=current_setting('kiko.test.a')::uuid;b uuid:=current_setting('kiko.test.b')::uuid;
 sa uuid:=current_setting('kiko.test.sa')::uuid;sb uuid:=current_setting('kiko.test.sb')::uuid;
 cid uuid;prepared uuid:=gen_random_uuid();reply jsonb;spec jsonb;video public.short_videos;
begin
 cid:=(public.social_action(a,sa,'conversation_open',jsonb_build_object('author_id',b))->'conversation'->>'id')::uuid;
 perform public.social_action(b,sb,'follow',jsonb_build_object('author_id',a,'value',true));
 perform public.social_action(a,sa,'follow',jsonb_build_object('author_id',b,'value',true));
 perform public.social_action(b,sb,'send_message',jsonb_build_object('conversation_id',cid,'id',gen_random_uuid(),'body','Pre-ban unread'));
 perform public.social_action(a,sa,'message_prepare',jsonb_build_object('conversation_id',cid,'id',prepared,'body','Prepared before ban','_image_hash',repeat('c',64)));
 update auth.users set banned_until=now()+interval '1 day' where id=b;
 -- Edge validation before the ban does not authorize any later SQL operation.
 for spec in select value from jsonb_array_elements(jsonb_build_array(
 jsonb_build_object('action','profile','author_id',b),jsonb_build_object('action','profile_videos','author_id',b),
 jsonb_build_object('action','conversation_open','author_id',b),jsonb_build_object('action','messages','conversation_id',cid),
 jsonb_build_object('action','send_message','conversation_id',cid,'id',gen_random_uuid(),'body','Post-ban'),
 jsonb_build_object('action','message_prepare','conversation_id',cid,'id',gen_random_uuid(),'body','Post-ban image','_image_hash',repeat('a',64)),
 jsonb_build_object('action','send_message','conversation_id',cid,'id',prepared,'body','Prepared before ban','_image_hash',repeat('c',64),'_media_validated',true),
 jsonb_build_object('action','follow','author_id',b,'value',true))) loop
 begin perform public.social_action(a,sa,spec->>'action',spec);raise exception 'Banned peer authorized: %',spec->>'action';exception when raise_exception then if sqlerrm<>'unavailable' then raise;end if;end;
 end loop;
 if private.social_person(a,b) is not null or private.community_author(b) is not null then raise exception 'Banned profile disclosed';end if;
 reply:=private.social_conversation(a,(select x from public.social_conversations x where id=cid));
 if reply->>'available'<>'false' or reply->'peer'<>'null'::jsonb or reply->'last_message'<>'null'::jsonb or reply->>'unread_count'<>'0' then raise exception 'Banned preview disclosure';end if;
 reply:=public.social_action(a,sa,'conversations','{}');if exists(select 1 from jsonb_array_elements(reply->'items') x where x->>'id'=cid::text) then raise exception 'Banned conversation listed';end if;
 reply:=public.social_action(a,sa,'notifications','{}');if exists(select 1 from jsonb_array_elements(reply->'items') x where x->'actor'->>'id'=b::text) then raise exception 'Banned notification listed';end if;
 if exists(select 1 from public.social_notifications n where n.user_id=a and n.actor_id=b and private.social_notification_visible(a,n)) then raise exception 'Banned notification counted';end if;
 reply:=public.social_action(a,sa,'followers',jsonb_build_object('author_id',a));if exists(select 1 from jsonb_array_elements(reply->'items') x where x->>'id'=b::text) then raise exception 'Banned follower listed';end if;
 reply:=public.social_action(a,sa,'following',jsonb_build_object('author_id',a));if exists(select 1 from jsonb_array_elements(reply->'items') x where x->>'id'=b::text) then raise exception 'Banned following listed';end if;
 if (public.social_action(a,sa,'unread','{}')->>'messages')::int<>(select coalesce(sum((private.social_conversation(a,x)->>'unread_count')::int),0) from public.social_conversations x where a in (low_id,high_id) and b not in (low_id,high_id)) then raise exception 'Banned unread counted';end if;
 for video in select * from public.short_videos where user_id=b loop if private.community_visible(a,video) then raise exception 'Banned video visible';end if;end loop;
 if nullif(current_setting('kiko.test.video_b',true),'') is not null then
 begin perform public.community_action(a,sa,'detail',jsonb_build_object('id',current_setting('kiko.test.video_b')::uuid));raise exception 'Banned community detail visible';exception when raise_exception then if sqlerrm<>'video_unavailable' then raise;end if;end;end if;
 -- Own blocklist remains manageable without disabled bio/avatar/work/count content.
 insert into public.user_blocks(user_id,author_id) values(a,b) on conflict do nothing;
 reply:=private.social_blocked_person(a,b);
 if reply->>'id'<>b::text or reply->'avatar_url'<>'null'::jsonb or reply->>'bio'<>'' or reply->>'display_name'<>'Unavailable account' then raise exception 'Unsafe blocked identity';end if;
 perform public.social_action(a,sa,'block',jsonb_build_object('author_id',b,'value',false));
 if exists(select 1 from public.user_blocks where user_id=a and author_id=b) then raise exception 'Cannot unblock disabled peer';end if;
 begin perform public.social_action(b,sb,'profile_update',jsonb_build_object('display_name','Banned actor','bio',''));raise exception 'Banned actor authorized';exception when raise_exception then if sqlerrm<>'invalid_session' then raise;end if;end;
 -- Soft deletion is a separate unavailable state even when no ban is set.
 update auth.users set banned_until=null,deleted_at=now() where id=b;
 if private.social_available(b) or private.social_person(a,b) is not null then raise exception 'Soft-deleted account visible';end if;
end $$;
rollback;

-- SOURCE ONLY: deleting an EXISTING disposable Auth fixture must cascade without hint FK errors.
begin;
do $$
declare a uuid:=current_setting('kiko.test.a')::uuid;b uuid:=current_setting('kiko.test.b')::uuid;
 sa uuid:=current_setting('kiko.test.sa')::uuid;sb uuid:=current_setting('kiko.test.sb')::uuid;
begin
 perform public.social_action(a,sa,'follow',jsonb_build_object('author_id',b,'value',true));
 perform public.social_action(b,sb,'follow',jsonb_build_object('author_id',a,'value',true));
 perform public.social_action(a,sa,'block',jsonb_build_object('author_id',b,'value',true));
 delete from auth.users where id=b;
 perform private.social_hint(b,'profile'); -- missing recipient must be harmless
 if exists(select 1 from public.profiles where id=b) or exists(select 1 from public.social_events where user_id=b) then raise exception 'Deleted recipient retained';end if;
 if exists(select 1 from public.user_blocks where author_id=b or user_id=b) or exists(select 1 from public.social_notifications where user_id=b or actor_id=b) then raise exception 'Cascade incomplete';end if;
end $$;
rollback;

-- SOURCE ONLY: cover reservation/commit and real mutual-follow count, isolated rollback fixtures.
begin;
do $$
declare a uuid:=current_setting('kiko.test.a')::uuid;b uuid:=current_setting('kiko.test.b')::uuid;
 sa uuid:=current_setting('kiko.test.sa')::uuid;sb uuid:=current_setting('kiko.test.sb')::uuid;
 ident uuid:=gen_random_uuid();reply jsonb;baseline int;payload jsonb;
begin
 payload:=jsonb_build_object('id',ident,'_image_hash',repeat('d',64));
 reply:=public.social_action(a,sa,'cover_prepare',payload);
 if reply->>'_upload_path'<>a::text||'/cover/'||ident::text||'.jpg' then raise exception 'Cover path not derived';end if;
 perform public.social_action(a,sa,'cover_prepare',payload);
 if (select count(*) from private.social_uploads where id=ident)<>1 then raise exception 'Cover retry duplicated';end if;
 begin perform public.social_action(a,sa,'cover_prepare',payload||jsonb_build_object('_image_hash',repeat('e',64)));raise exception 'Cover image changed';exception when raise_exception then if sqlerrm<>'immutable_conflict' then raise;end if;end;
 begin perform public.social_action(a,sa,'avatar_prepare',payload);raise exception 'Cover reservation reused as avatar';exception when raise_exception then if sqlerrm<>'immutable_conflict' then raise;end if;end;
 begin perform public.social_action(b,sb,'cover_prepare',payload);raise exception 'Foreign cover reservation reused';exception when raise_exception then if sqlerrm<>'immutable_conflict' then raise;end if;end;
 begin perform public.social_action(a,sa,'cover_commit',payload);raise exception 'Unattested cover committed';exception when raise_exception then if sqlerrm<>'upload_incomplete' then raise;end if;end;
 -- Simulated verified-service attestation; no Storage operation is executed by this SQL source.
 reply:=public.social_action(a,sa,'cover_commit',payload||jsonb_build_object('_media_validated',true));
 perform public.social_action(a,sa,'cover_commit',payload||jsonb_build_object('_media_validated',true));
 if (select cover_url from public.profiles where id=a)<>'social:'||a::text||'/cover/'||ident::text||'.jpg' then raise exception 'Cover stored signed URL';end if;
 if reply->'profile'->>'_profile_cover_path'<>a::text||'/cover/'||ident::text||'.jpg' or reply->'profile'->'cover_url'<>'null'::jsonb then raise exception 'Cover DTO path/sign boundary wrong';end if;
 delete from public.user_follows where (user_id=a and author_id=b) or (user_id=b and author_id=a);
 baseline:=(private.social_person(a,a)->>'friend_count')::int;
 perform public.social_action(a,sa,'follow',jsonb_build_object('author_id',b,'value',true));
 if (private.social_person(a,a)->>'friend_count')::int<>baseline then raise exception 'One-way follow counted as friend';end if;
 perform public.social_action(b,sb,'follow',jsonb_build_object('author_id',a,'value',true));
 if (private.social_person(a,a)->>'friend_count')::int<>baseline+1 then raise exception 'Mutual follow not counted';end if;
 update auth.users set banned_until=now()+interval '1 day' where id=b;
 if (private.social_person(a,a)->>'friend_count')::int<>baseline then raise exception 'Banned friend counted';end if;
 update auth.users set banned_until=null where id=b;
 perform public.social_action(a,sa,'block',jsonb_build_object('author_id',b,'value',true));
 if (private.social_person(a,a)->>'friend_count')::int<>baseline then raise exception 'Blocked friend counted';end if;
 reply:=private.social_blocked_person(a,b);
 if reply->'cover_url'<>'null'::jsonb or reply->>'friend_count'<>'0' then raise exception 'Blocked cover/count disclosed';end if;
 update auth.users set banned_until=now()+interval '1 day' where id=a;
 begin perform public.social_action(a,sa,'cover_commit',payload||jsonb_build_object('_media_validated',true));raise exception 'Banned actor cover commit accepted';exception when raise_exception then if sqlerrm<>'invalid_session' then raise;end if;end;
end $$;
rollback;
