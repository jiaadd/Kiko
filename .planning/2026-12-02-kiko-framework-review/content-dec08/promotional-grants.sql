begin;
do $gift$
declare item jsonb; uid uuid; changed integer;
begin
 for item in select value from jsonb_array_elements('[{"id":"a40224f2-428f-400b-a12c-e8008b8137ae","email":"climb1208.3ea69ef27f30@kiko.invalid"},{"id":"6a918692-d6ca-4249-9091-44eaab0dfef8","email":"climb1208.2853bc8badf3@kiko.invalid"},{"id":"06e7dba9-b658-41f6-b11d-5d4b05d27dc5","email":"climb1208.72f779e229b7@kiko.invalid"},{"id":"04ad5ef2-9199-4cf8-b021-d02744cfe998","email":"climb1208.43fd4b3ffed9@kiko.invalid"},{"id":"d2e4d83d-659a-4e59-a3d8-101c9164c45f","email":"climb1208.08c764120a65@kiko.invalid"},{"id":"eb8c01a2-b4fc-43d6-919b-880e40ee2673","email":"climb1208.b19c9d417d6f@kiko.invalid"},{"id":"86f5455d-1bb0-4e99-9854-74bd6125079c","email":"climb1208.3ffe149dca79@kiko.invalid"},{"id":"72be43e5-2a8f-48ea-9c1f-955ccba77f1c","email":"climb1208.396fef0345ed@kiko.invalid"},{"id":"23fbfe71-e1c8-49a4-bcbf-9765b7006800","email":"climb1208.cb7e06334c8e@kiko.invalid"},{"id":"7474d030-1b25-4a75-9a9b-c071f10f32f1","email":"climb1208.9feed5cd99ac@kiko.invalid"}]'::jsonb) loop
  uid:=(item->>'id')::uuid;
  if not exists(select 1 from auth.users where id=uid and email=item->>'email') then raise exception 'Owned account mismatch';end if;
  insert into private.wallets(user_id) values(uid) on conflict do nothing;
  perform 1 from private.wallets where user_id=uid for update;
  insert into private.diamond_ledger(user_id,event_key,kind,amount)
   values(uid,'content-review:2026-12-08','promotional',99) on conflict do nothing;
  get diagnostics changed=row_count;
  if changed=1 then update private.wallets set available=available+99 where user_id=uid;end if;
 end loop;
end $gift$;
commit;
select count(*) as owned_gift_count,sum(amount) as promotional_coins from private.diamond_ledger where event_key='content-review:2026-12-08';
