begin;
do $$
declare u uuid:='2e35f25f-6335-4600-a7ee-7fadb22631e8'; sid uuid; rid uuid:=gen_random_uuid(); cid uuid:=gen_random_uuid(); p1 uuid:=gen_random_uuid();p2 uuid:=gen_random_uuid();v jsonb;quote uuid;failure_text text;
begin
 select id into sid from auth.sessions where user_id=u limit 1;
 perform public.companion_action(u,sid,'age','{"is_adult":true}');
 perform public.companion_action(u,sid,'consent','{"accept":true,"version":"companion-v1"}');
 perform public.companion_action(u,sid,'preferences','{"changes":{"role_id":"luna"}}');
 perform public.companion_action(u,sid,'new_chat',jsonb_build_object('request_id',cid));
 v:=public.companion_action(u,sid,'prepare_audio',jsonb_build_object('request_id',rid));
 assert v->>'path'=u::text||'/'||rid::text||'.m4a','server audio allocation';
 assert not private.account_deletion_retired('companion-audio',v->>'path',null,null),'live recording not retired';
 perform public.companion_action(u,sid,'discard_audio',jsonb_build_object('path',v->>'path'));
 assert private.account_deletion_retired('companion-audio',v->>'path',null,null),'discarded recording retired';
 assert not private.account_deletion_retired('companion-audio',u::text||'/'||gen_random_uuid()::text||'.m4a',null,null),'unrelated recording not retired';
 assert private.account_deletion_storage_safe(),'all four private standard buckets';
 begin perform public.companion_action(u,sid,'submit',jsonb_build_object('request_id',rid,'conversation_id',cid,'question','Voice test','audio_path',v->>'path','audio_duration',3),true,now()+interval '1 hour');raise exception 'discarded audio accepted';exception when others then get stacked diagnostics failure_text=message_text;assert failure_text='invalid_audio','discarded recording gate';end;
 insert into private.companion_photos(id,role_id,slug,title,tags,preview_asset,storage_path) values(p1,'luna','qa-two','QA two','{}','qa','qa/two.jpg'),(p2,'luna','qa-three','QA three','{}','qa','qa/three.jpg');
 v:=public.companion_action(u,sid,'offers');quote:=(v#>>'{items,0,id}')::uuid;
 assert (v#>>'{items,0,count}')::int=2,'real two-photo bundle';assert (v#>>'{items,0,price}')::int=18,'bundle quoted total';assert jsonb_array_length(v#>'{items,0,photos}')=2,'specific photos visible before purchase';
 perform public.companion_action(u,sid,'unlock',jsonb_build_object('request_id',gen_random_uuid(),'photo_id',p1));
 begin perform public.companion_action(u,sid,'unlock',jsonb_build_object('request_id',gen_random_uuid(),'quote_id',quote));raise exception 'stale quote accepted';exception when others then get stacked diagnostics failure_text=message_text;assert failure_text='quote_changed','stale quote rejects duplicate entitlement charge';end;
end $$;
rollback;
select 'Media ownership, discard cleanup, voice validation, real bundle pricing and stale quote assertions passed; all changes rolled back.' as result;
