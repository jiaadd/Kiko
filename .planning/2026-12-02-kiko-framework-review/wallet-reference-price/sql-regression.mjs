import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { PGlite } from '/tmp/hihey-pglite/package/dist/index.js';
const db = new PGlite();
let checks = 0;
const check = (value, message) => { assert.ok(value, message); checks++; };
try {
  await db.exec(`create role anon; create role authenticated; create role service_role;
    create schema private;
    create table private.commerce_catalog(product_id text primary key,reference_usd numeric(8,2));
    insert into private.commerce_catalog values('first',0.99),('added',14.99);
    create function public.commerce_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$begin
      if p_user_id is null or p_session_id is null then raise exception 'invalid_session'; end if;
      if p_action='snapshot' then return jsonb_build_object('wallet',jsonb_build_object('available',475),'catalog_version','test-v1','products',jsonb_build_array(jsonb_build_object('product_id','first','diamonds',100),jsonb_build_object('product_id','added','diamonds',2100))); end if;
      return jsonb_build_object('user',p_user_id,'session',p_session_id,'action',p_action,'payload',p_payload); end;$$;
    revoke all on function public.commerce_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
    grant execute on function public.commerce_action(uuid,uuid,text,jsonb) to service_role;`);
  if (!process.argv.includes('--baseline')) {
    const migration = await fs.readFile(new URL('../../../supabase/migrations/20261204071255_wallet_catalog_reference_prices.sql', import.meta.url), 'utf8');
    await db.exec(migration);
  }
  const user='11111111-1111-4111-8111-111111111111', session='22222222-2222-4222-8222-222222222222';
  const snapshot=(await db.query('select public.commerce_action($1,$2,\'snapshot\',\'{}\') as result',[user,session])).rows[0].result;
  check(snapshot.products[0].reference_usd==='0.99','first USD value comes from catalog');
  check(snapshot.products[1].reference_usd==='14.99','added USD tier preserved');
  check(snapshot.products.map(x=>x.product_id).join(',')==='first,added','order preserved');
  check(snapshot.products.map(x=>x.diamonds).join(',')==='100,2100','amounts untouched');
  check(snapshot.wallet.available===475 && snapshot.catalog_version==='test-v1','wallet/version untouched');
  const forwarded=(await db.query('select public.commerce_action($1,$2,\'begin_order\',$3) as result',[user,session,{product_id:'added',request_id:session}])).rows[0].result;
  check(forwarded.user===user && forwarded.session===session && forwarded.action==='begin_order','identity/action forwarded');
  check(forwarded.payload.product_id==='added' && forwarded.payload.request_id===session,'payload forwarded');
  await assert.rejects(db.query('select public.commerce_action(null,null,\'snapshot\',\'{}\')'),/invalid_session/); checks++;
  const acl=(await db.query(`select has_function_privilege('anon','public.commerce_action(uuid,uuid,text,jsonb)','execute') as anon,
      has_function_privilege('authenticated','public.commerce_action(uuid,uuid,text,jsonb)','execute') as client,
      has_function_privilege('service_role','public.commerce_action(uuid,uuid,text,jsonb)','execute') as service,
      has_function_privilege('service_role','private.commerce_action_before_catalog_prices(uuid,uuid,text,jsonb)','execute') as legacy`)).rows[0];
  check(!acl.anon && !acl.client && acl.service && !acl.legacy,'only public service entry can execute');
  console.log(JSON.stringify({checks,failures:0}));
} finally { await db.close(); }
