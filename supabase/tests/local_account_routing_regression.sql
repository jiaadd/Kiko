-- Only configuration changes inside this transaction; always rolled back.
begin;
do $$
declare
  a_user uuid;
  a_session uuid;
  b_user uuid;
  b_session uuid;
  result jsonb;
  bundle text;
begin
  select u.id,s.id into a_user,a_session
  from auth.users u join auth.sessions s on s.user_id=u.id
  join kiko_qa.entry_overrides o on o.user_id=u.id and o.variant='a'
  where private.social_live(u.id,s.id)
  order by s.created_at desc limit 1;
  if a_user is null then raise exception 'No real live designated account session for integration test'; end if;
  select u.id,s.id into b_user,b_session
  from auth.users u join auth.sessions s on s.user_id=u.id
  where private.social_live(u.id,s.id)
    and not exists(select 1 from kiko_qa.entry_overrides o where o.user_id=u.id)
  order by s.created_at desc limit 1;
  if b_user is null then raise exception 'No real live default account session for integration test'; end if;

  execute 'set local role service_role';
  foreach bundle in array array['im.seex.sao2','com.kiko.travelcommunity'] loop
    result:=public.qa_entry_route(a_user,a_session,bundle);
    if result<>jsonb_build_object('environment','qa','variant','a') then raise exception 'A group mismatch'; end if;
    result:=public.qa_entry_route(b_user,b_session,bundle);
    if result<>jsonb_build_object('environment','qa','variant','b') then raise exception 'Default B group mismatch'; end if;
  end loop;
  begin
    perform public.qa_entry_route(a_user,'00000000-0000-4000-8000-000000000000','im.seex.sao2');
    raise exception 'Missing session must fail';
  exception when sqlstate '28000' then null; end;
  foreach bundle in array array['com.kiko.travelcommunity.tests','im.seex.sao2.tests','com.example.other'] loop
    begin
      perform public.qa_entry_route(a_user,a_session,bundle);
      raise exception 'Unit-test or unknown bundle must fail';
    exception when sqlstate '22023' then null; end;
  end loop;
  execute 'reset role';

  execute 'set local role authenticated';
  begin
    perform public.qa_entry_route(a_user,a_session,'im.seex.sao2');
    raise exception 'Client must not invoke privileged RPC';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from kiko_qa.entry_overrides;
    raise exception 'Client must not read group overrides';
  exception when insufficient_privilege then null; end;
  execute 'reset role';

  execute 'set local role anon';
  begin
    perform public.qa_entry_route(a_user,a_session,'im.seex.sao2');
    raise exception 'Anonymous must not invoke privileged RPC';
  exception when insufficient_privilege then null; end;
  execute 'reset role';

  if has_table_privilege('service_role','kiko_qa.entry_overrides','insert,update,delete') then
    raise exception 'Endpoint role must not edit overrides';
  end if;
  if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='kiko_qa' and c.relkind='r' and not c.relrowsecurity) then
    raise exception 'Missing RLS on QA table';
  end if;
  update kiko_qa.entry_settings set enabled=false where singleton;
  execute 'set local role service_role';
  begin
    perform public.qa_entry_route(b_user,b_session,'im.seex.sao2');
    raise exception 'Disabled routing must fail instead of falling back';
  exception when sqlstate '55000' then null; end;
  execute 'reset role';
end;
$$;
rollback;
select jsonb_build_object('local_routing_regression','passed','checks',14,'configuration_mutations','rolled_back') as result;
