-- Wake the existing relay immediately after first durable receipt acceptance.
-- Existing cron, leases, immutable envelopes, ACLs and client response stay unchanged.
CREATE OR REPLACE FUNCTION public.local_b_relay_accept(p_user_id uuid, p_session_id uuid, p_bundle_id text, p_app_version text, p_device_no text, p_order_code text, p_product_id text, p_transaction_id text, p_payload text, p_environment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  route jsonb;
  saved private.local_b_relay_orders%rowtype;
  envelope jsonb;
  inserted boolean;
  token text;
begin
  -- Recheck the live server route atomically with persistence; caller-supplied metadata is never authority.
  route:=public.qa_entry_route(p_user_id,p_session_id,p_bundle_id);
  if route->>'environment' is distinct from 'qa' or route->>'variant' is distinct from 'b' then
    raise exception 'entry_not_allowed' using errcode='42501'; end if;
  if p_app_version is null or length(btrim(p_app_version)) not between 1 and 64
    or p_device_no is null or p_device_no !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or p_order_code is null or length(btrim(p_order_code))=0 or length(p_order_code)>512
    or p_product_id is null or length(btrim(p_product_id))=0 or length(p_product_id)>255
    or p_transaction_id is null or p_transaction_id !~ '^[0-9]{1,64}$'
    or p_payload is null or length(p_payload) not between 4 and 2800000 or length(p_payload)%4<>0
    or p_payload !~ '^[A-Za-z0-9+/]*={0,2}$' or p_environment is null or p_environment not in ('Sandbox','Production') then
    raise exception 'invalid_request' using errcode='22023'; end if;
  envelope:=jsonb_build_object('lg3m7f8d',p_app_version,'g51usk3ix9',p_device_no,
    'fnpwczue',p_transaction_id,'jopqqh4z',p_payload,'z3xe7ik0y0',p_order_code);
  insert into private.local_b_relay_orders(user_id,accepted_session_id,bundle_id,environment,order_code,product_id,
    transaction_id,app_version,device_no,payload_sha256,upstream_envelope)
  values(p_user_id,p_session_id,p_bundle_id,p_environment,p_order_code,p_product_id,p_transaction_id,p_app_version,
    p_device_no,extensions.digest(p_payload,'sha256'),envelope)
  on conflict do nothing returning * into saved;
  inserted:=found;
  if not inserted then
    select * into saved from private.local_b_relay_orders
    where bundle_id=p_bundle_id and environment=p_environment and order_code=p_order_code for update;
    if not found or saved.user_id is distinct from p_user_id or saved.product_id is distinct from p_product_id
      or saved.transaction_id is distinct from p_transaction_id or saved.upstream_envelope is distinct from envelope then
      raise exception 'binding_conflict' using errcode='23505'; end if;
  end if;
  -- Persist the order and one capability-only dispatch wake in the same commit.
  -- Duplicate acceptances keep the existing delivery; cron still handles recovery.
  if inserted then
    token:=encode(extensions.gen_random_bytes(32),'hex');
    insert into private.local_b_relay_wakes(token_hash,expires_at)
      values(extensions.digest(token,'sha256'),clock_timestamp()+interval '2 minutes');
    perform net.http_post(
      url:='https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/local-entry-confirm/dispatch',
      headers:='{"Content-Type":"application/json"}'::jsonb,
      body:=jsonb_build_object('wakeToken',token),timeout_milliseconds:=55000);
  end if;
  return jsonb_build_object('accepted',true,'registrationId',saved.id,'deliveryStatus',saved.status,'duplicate',not inserted);
end $function$;
