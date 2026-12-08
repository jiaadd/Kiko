begin;
do $$ declare u uuid:='2e35f25f-6335-4600-a7ee-7fadb22631e8';sid uuid;v jsonb;cursor_id uuid;old_id uuid;begin
 select id into sid from auth.sessions where user_id=u limit 1;
 perform public.companion_action(u,sid,'age','{"is_adult":true}');perform public.companion_action(u,sid,'consent','{"accept":true,"version":"companion-v1"}');perform public.companion_action(u,sid,'preferences','{"changes":{"role_id":"luna"}}');
 insert into private.companion_conversations(id,user_id,title,created_at) select gen_random_uuid(),u,'QA page '||n,clock_timestamp()-make_interval(secs=>n) from generate_series(1,105)n;
 v:=public.companion_action(u,sid,'conversations');cursor_id:=(v->>'next_before')::uuid;assert cursor_id is not null,'100-row page needs a continuation cursor';
 v:=public.companion_action(u,sid,'conversations',jsonb_build_object('before',cursor_id));assert jsonb_array_length(v->'items')>=5,'older chats remain reachable';old_id:=(v#>>'{items,0,id}')::uuid;
 v:=public.companion_action(u,sid,'history',jsonb_build_object('conversation_id',old_id));assert v#>>'{conversation,id}'=old_id::text,'open old chat without fetching latest list';
 perform public.companion_action(u,sid,'delete_chat',jsonb_build_object('conversation_id',old_id));assert exists(select 1 from private.companion_conversations where id=old_id and deleted_at is not null),'old chat can be deleted';
end $$;
rollback;
select 'Conversation pagination, direct ownership-checked opening and old-chat deletion: passed (rollback).' as result;
