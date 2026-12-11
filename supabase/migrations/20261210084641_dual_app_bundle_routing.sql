-- Two actual App bundles share the configured account groups.
-- Preserve the legacy singular bundle_id for old readers; new routing uses the explicit allowlist.
alter table kiko_qa.entry_settings add column allowed_bundle_ids text[] not null
  default array['im.seex.sao2','com.kiko.travelcommunity']::text[];
alter table kiko_qa.entry_settings add constraint entry_settings_allowed_bundle_ids_check check (
  cardinality(allowed_bundle_ids) between 1 and 2
  and array_position(allowed_bundle_ids,null) is null
  and allowed_bundle_ids <@ array['im.seex.sao2','com.kiko.travelcommunity']::text[]
);
create or replace function public.qa_entry_route(p_user_id uuid,p_session_id uuid,p_bundle_id text)
returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  configuration kiko_qa.entry_settings%rowtype;
  destination text;
begin
  if p_user_id is null or p_session_id is null or not private.social_live(p_user_id,p_session_id) then
    raise exception 'invalid_session' using errcode='28000';
  end if;
  select * into configuration from kiko_qa.entry_settings where singleton;
  if not found or not configuration.enabled then
    raise exception 'qa_routing_unavailable' using errcode='55000';
  end if;
  if p_bundle_id is null or not (p_bundle_id=any(configuration.allowed_bundle_ids)) then
    raise exception 'invalid_request' using errcode='22023';
  end if;
  select variant into destination from kiko_qa.entry_overrides where user_id=p_user_id;
  return jsonb_build_object('environment','qa','variant',coalesce(destination,configuration.default_variant));
end;
$$;
-- Only extend the bundle check; retain all existing ownership, frozen-envelope and unique constraints.
alter table private.local_b_relay_orders drop constraint local_b_relay_orders_bundle_id_check;
alter table private.local_b_relay_orders add constraint local_b_relay_orders_bundle_id_check
  check (bundle_id in ('im.seex.sao2','com.kiko.travelcommunity'));
comment on column kiko_qa.entry_settings.allowed_bundle_ids is 'Actual App bundles only; XCTest bundle IDs are not application entries.';
