-- Expose configured USD catalog prices without changing any financial action.
alter function public.commerce_action(uuid,uuid,text,jsonb) rename to commerce_action_before_catalog_prices;
alter function public.commerce_action_before_catalog_prices(uuid,uuid,text,jsonb) set schema private;
revoke all on function private.commerce_action_before_catalog_prices(uuid,uuid,text,jsonb) from public,anon,authenticated,service_role;

create function public.commerce_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; priced_products jsonb;
begin
 -- The existing action owns live-session checks, wallet locking and all writes.
 result := private.commerce_action_before_catalog_prices(p_user_id,p_session_id,p_action,p_payload);
 if p_action='snapshot' and jsonb_typeof(result->'products')='array' then
  select coalesce(jsonb_agg(item.value || jsonb_build_object('reference_usd',catalog.reference_usd::text) order by item.ordinality),'[]'::jsonb)
  into priced_products
  from jsonb_array_elements(result->'products') with ordinality as item(value,ordinality)
  left join private.commerce_catalog catalog on catalog.product_id=item.value->>'product_id';
  result := jsonb_set(result,'{products}',priced_products);
 end if;
 return result;
end;
$$;
alter function public.commerce_action(uuid,uuid,text,jsonb) owner to postgres;
revoke all on function public.commerce_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.commerce_action(uuid,uuid,text,jsonb) to service_role;
