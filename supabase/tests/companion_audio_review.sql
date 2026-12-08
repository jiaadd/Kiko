begin;
do $$
declare
 u uuid:='2e35f25f-6335-4600-a7ee-7fadb22631e8'; peer uuid; sid uuid;
 cid uuid:=gen_random_uuid(); other_cid uuid:=gen_random_uuid(); eid uuid:=gen_random_uuid(); other_eid uuid:=gen_random_uuid();
 v jsonb; failure_text text;
begin
 select id into sid from auth.sessions where user_id=u limit 1;
 select id into peer from public.profiles where id<>u limit 1;
 assert sid is not null and peer is not null,'owned QA fixtures require an existing session and distinct peer';
 perform public.companion_action(u,sid,'age','{"is_adult":true}');
 perform public.companion_action(u,sid,'consent','{"accept":true,"version":"companion-v1"}');
 perform public.companion_action(u,sid,'preferences','{"changes":{"role_id":"luna"}}');
 insert into private.companion_conversations(id,user_id) values(cid,u),(other_cid,peer);
 insert into private.companion_entries(id,user_id,conversation_id,kind,role_id,question,answer,audio_path,audio_duration)
 values(eid,u,cid,'reply','luna','Hello','Hi',u::text||'/qa.m4a',1),
       (other_eid,peer,other_cid,'reply','luna','Hello','Hi',peer::text||'/qa.m4a',1);
 v:=public.companion_action(u,sid,'audio',jsonb_build_object('entry_id',eid));
 assert v->>'_audio_path'=u::text||'/qa.m4a','owner can request a fresh private playback link';
 assert (v->>'audio_duration')::numeric=1,'recording duration retained';
 begin
  perform public.companion_action(u,sid,'audio',jsonb_build_object('entry_id',other_eid));
  raise exception 'cross-owner audio accepted';
 exception when others then get stacked diagnostics failure_text=message_text; assert failure_text='not_found','peer recording denied';end;
 perform public.companion_action(u,sid,'delete_chat',jsonb_build_object('conversation_id',cid));
 begin
  perform public.companion_action(u,sid,'audio',jsonb_build_object('entry_id',eid));
  raise exception 'deleted-chat audio accepted';
 exception when others then get stacked diagnostics failure_text=message_text; assert failure_text='not_found','deleted recording denied';end;
end $$;
rollback;
select 'Fresh audio ownership, cross-owner denial and deleted-chat denial: passed (rollback).' as result;
