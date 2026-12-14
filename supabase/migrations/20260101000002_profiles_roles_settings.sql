-- profiles: one row per auth user
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  username citext unique,
  avatar_url text,
  country text,
  gaming_name text,
  free_fire_uid text,
  bio text,
  discord text, whatsapp text, telegram text, youtube text,
  facebook text, instagram text, tiktok text,
  custom_links jsonb not null default '[]'::jsonb,
  account_type public.account_type,
  profile_completed boolean not null default false,
  is_suspended boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_format check (username is null or username ~ '^[a-zA-Z0-9_]{3,20}$'),
  constraint ff_uid_format check (free_fire_uid is null or free_fire_uid ~ '^[0-9]{6,15}$'),
  constraint bio_len check (bio is null or char_length(bio) <= 200)
);
create unique index profiles_free_fire_uid_key on public.profiles(free_fire_uid) where free_fire_uid is not null;
create trigger trg_profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();

-- Admin roles: never client-writable
create table public.user_roles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  admin_level public.admin_level not null,
  granted_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.user_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  language text not null default 'en' check (language in ('en','bn')),
  low_performance_mode boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger trg_user_settings_updated before update on public.user_settings
  for each row execute function public.set_updated_at();

-- Auth helpers (security definer so RLS does not recurse)
create or replace function public.is_admin(uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = uid);
$$;
create or replace function public.is_super_admin(uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = uid and admin_level = 'super_admin');
$$;

-- Auto-create profile + settings on signup
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, avatar_url)
  values (new.id, new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'avatar_url');
  insert into public.user_settings (user_id) values (new.id);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Protect sensitive profile columns from client updates
create or replace function public.protect_profile_columns()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_suspended := old.is_suspended;
    -- account type may be set once, never changed by the client
    if old.account_type is not null then new.account_type := old.account_type; end if;
  end if;
  -- profile_completed is derived, never trusted from the client
  new.profile_completed := (
    new.full_name is not null and new.username is not null and new.avatar_url is not null
    and new.country is not null and new.gaming_name is not null
    and new.free_fire_uid is not null and new.bio is not null and new.account_type is not null
  );
  return new;
end $$;
create trigger trg_profiles_protect before insert or update on public.profiles
  for each row execute function public.protect_profile_columns();

-- RLS
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.user_settings enable row level security;

create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- user_roles: users may read only their own; no client insert/update/delete (service role only)
create policy user_roles_select_own on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.is_super_admin());

create policy settings_own on public.user_settings for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
