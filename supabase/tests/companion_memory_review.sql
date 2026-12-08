begin;
do $$ declare u uuid:='2e35f25f-6335-4600-a7ee-7fadb22631e8';sid uuid;cid uuid:=gen_random_uuid();rid uuid:=gen_random_uuid();v jsonb;begin
 select id into sid from auth.sessions where user_id=u limit 1;
 perform public.companion_action(u,sid,'age','{"is_adult":true}');perform public.companion_action(u,sid,'consent','{"accept":true,"version":"companion-v1"}');perform public.companion_action(u,sid,'preferences','{"changes":{"role_id":"luna","memory_enabled":true}}');perform public.companion_action(u,sid,'new_chat',jsonb_build_object('request_id',cid));
 v:=public.companion_action(u,sid,'submit',jsonb_build_object('request_id',rid,'conversation_id',cid,'question','I enjoy collecting books.'),true,now()+interval '1 hour');
 perform public.companion_finish(u,rid,(v#>>'{_work,fence}')::uuid,'{"reply":"Books are lovely.","memories":["Enjoys collecting books"]}');
 perform public.companion_action(u,sid,'clear_memories');
 v:=public.companion_action(u,sid,'submit',jsonb_build_object('request_id',gen_random_uuid(),'conversation_id',cid,'question','Hello again.'),true,now()+interval '1 hour');
 assert jsonb_array_length(v#>'{_work,context,history}')=0,'deleted memory must not be reintroduced from old chat context';
 v:=public.companion_action(u,sid,'history',jsonb_build_object('conversation_id',cid));assert jsonb_array_length(v->'items')=1,'visible history stays available';
end $$;
rollback;
select 'Memory deletion excludes old provider context and preserves visible history: passed (rollback).' as result;
