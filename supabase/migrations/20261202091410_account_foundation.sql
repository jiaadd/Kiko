create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Traveler'
    check (char_length(btrim(display_name)) between 1 and 40 and display_name !~ '[[:cntrl:]]'),
  avatar_url text check (avatar_url is null or char_length(avatar_url) <= 2048),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
revoke all on public.profiles from public, anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;
grant all on public.profiles to service_role;

create policy "profiles_select_own" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create function private.create_profile_for_auth_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_display_name text;
begin
  v_display_name := pg_catalog.btrim(pg_catalog.regexp_replace(
    pg_catalog.left(case
      when pg_catalog.jsonb_typeof(new.raw_user_meta_data->'display_name') = 'string'
        then new.raw_user_meta_data->>'display_name'
      else ''
    end, 400), '[[:cntrl:]]', '', 'g'));
  v_display_name := pg_catalog.left(v_display_name, 40);
  if v_display_name = '' then v_display_name := 'Traveler'; end if;
  insert into public.profiles (id, display_name) values (new.id, v_display_name);
  return new;
end;
$$;
revoke all on function private.create_profile_for_auth_user() from public, anon, authenticated;

create trigger on_auth_user_created_create_profile
  after insert on auth.users for each row
  execute function private.create_profile_for_auth_user();

create function private.touch_profile_updated_at()
returns trigger language plpgsql security invoker set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;
revoke all on function private.touch_profile_updated_at() from public, anon, authenticated;

create trigger on_profile_update_touch_timestamp
  before update on public.profiles for each row
  execute function private.touch_profile_updated_at();

create table private.account_rate_limits (
  key_hash text not null check (key_hash ~ '^[A-Za-z0-9_-]{43}$'),
  bucket text not null check (bucket in ('login_email', 'login_ip', 'register_email', 'register_ip')),
  window_start timestamptz not null,
  request_count integer not null check (request_count between 1 and 100),
  primary key (key_hash, bucket, window_start)
);
create index account_rate_limits_window_idx on private.account_rate_limits (window_start);
alter table private.account_rate_limits enable row level security;
revoke all on private.account_rate_limits from public, anon, authenticated;

create function public.account_email_exists(p_email text)
returns boolean language sql security definer set search_path = ''
as $$
  select exists (
    select 1 from auth.users u
    where pg_catalog.lower(u.email) = pg_catalog.lower(p_email)
  );
$$;
revoke all on function public.account_email_exists(text) from public, anon, authenticated;
grant execute on function public.account_email_exists(text) to service_role;

create function public.account_rate_limit(
  p_action text,
  p_email_hash text,
  p_ip_hash text default null
)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_window interval;
  v_start timestamptz;
  v_email_limit integer;
  v_ip_limit integer;
  v_email_allowed boolean := false;
  v_ip_allowed boolean := false;
begin
  if p_action = 'login' then
    v_window := interval '15 minutes';
    v_email_limit := 10;
    v_ip_limit := 100;
  elsif p_action = 'register' then
    v_window := interval '1 hour';
    v_email_limit := 5;
    v_ip_limit := 50;
  else
    raise exception 'Invalid rate action' using errcode = '22023';
  end if;
  if p_email_hash is null or p_email_hash !~ '^[A-Za-z0-9_-]{43}$'
    or (p_ip_hash is not null and p_ip_hash !~ '^[A-Za-z0-9_-]{43}$') then
    raise exception 'Invalid rate key' using errcode = '22023';
  end if;

  -- Each call removes buckets outside the longest live window. No raw email or IP is stored.
  delete from private.account_rate_limits
    where window_start < v_now - interval '2 hours';
  v_start := pg_catalog.date_bin(v_window, v_now, timestamptz '2000-01-01 00:00:00+00');

  insert into private.account_rate_limits (key_hash, bucket, window_start, request_count)
    values (p_email_hash, p_action || '_email', v_start, 1)
    on conflict (key_hash, bucket, window_start) do update
      set request_count = private.account_rate_limits.request_count + 1
      where private.account_rate_limits.request_count < v_email_limit
    returning true into v_email_allowed;
  if not coalesce(v_email_allowed, false) then return false; end if;

  if p_ip_hash is null then return true; end if;
  insert into private.account_rate_limits (key_hash, bucket, window_start, request_count)
    values (p_ip_hash, p_action || '_ip', v_start, 1)
    on conflict (key_hash, bucket, window_start) do update
      set request_count = private.account_rate_limits.request_count + 1
      where private.account_rate_limits.request_count < v_ip_limit
    returning true into v_ip_allowed;
  return coalesce(v_ip_allowed, false);
end;
$$;
revoke all on function public.account_rate_limit(text, text, text) from public, anon, authenticated;
grant execute on function public.account_rate_limit(text, text, text) to service_role;
