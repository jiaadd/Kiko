-- A separate local-development route; existing account endpoints do not read it.
create schema kiko_qa;
revoke all on schema kiko_qa from public, anon, authenticated;
grant usage on schema kiko_qa to service_role;

create table kiko_qa.entry_settings (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  bundle_id text not null check (bundle_id = 'im.seex.sao2'),
  default_variant text not null check (default_variant in ('a', 'b'))
);
create table kiko_qa.entry_overrides (
  user_id uuid primary key references auth.users(id) on delete cascade,
  variant text not null check (variant in ('a', 'b')),
  updated_at timestamptz not null default now()
);
alter table kiko_qa.entry_settings enable row level security;
alter table kiko_qa.entry_overrides enable row level security;
revoke all on kiko_qa.entry_settings, kiko_qa.entry_overrides from public, anon, authenticated;
grant select on kiko_qa.entry_settings, kiko_qa.entry_overrides to service_role;
insert into kiko_qa.entry_settings(singleton, enabled, bundle_id, default_variant)
values (true, true, 'im.seex.sao2', 'b');

-- Reuse the established server-side session predicate. Only the server role gains access.
grant usage on schema private to service_role;
grant execute on function private.social_live(uuid,uuid) to service_role;

create function public.qa_entry_route(p_user_id uuid, p_session_id uuid, p_bundle_id text)
returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  configuration kiko_qa.entry_settings%rowtype;
  destination text;
begin
  if p_user_id is null or p_session_id is null or not private.social_live(p_user_id,p_session_id) then
    raise exception 'invalid_session' using errcode = '28000';
  end if;
  select * into configuration from kiko_qa.entry_settings where singleton;
  if not found or not configuration.enabled then
    raise exception 'qa_routing_unavailable' using errcode = '55000';
  end if;
  if p_bundle_id is distinct from configuration.bundle_id then
    raise exception 'invalid_request' using errcode = '22023';
  end if;
  select variant into destination from kiko_qa.entry_overrides where user_id = p_user_id;
  return jsonb_build_object('environment','qa','variant',coalesce(destination,configuration.default_variant));
end;
$$;
revoke all on function public.qa_entry_route(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.qa_entry_route(uuid,uuid,text) to service_role;

comment on schema kiko_qa is 'Isolated local-development configuration; not used by existing Kiko production endpoints.';
