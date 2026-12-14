-- ESPORTS BD — complete database schema (Phase 01), generated from supabase/migrations/*.sql in order.
-- Run once on a NEW Supabase project (SQL Editor) or use the individual migrations with the Supabase CLI.
-- Do NOT run both on the same project.

-- ============================================================
-- 20260101000001_extensions_and_helpers.sql
-- ============================================================
-- Extensions and shared helpers
create extension if not exists "pgcrypto";
create extension if not exists "citext";

-- Generic updated_at trigger
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- Enums
create type public.account_type as enum ('player', 'manager');
create type public.admin_level as enum ('admin', 'super_admin');
create type public.invitation_status as enum ('pending', 'accepted', 'declined', 'cancelled', 'expired');
create type public.team_member_role as enum ('main_player', 'substitute');

-- ============================================================
-- 20260101000002_profiles_roles_settings.sql
-- ============================================================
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

-- ============================================================
-- 20260101000003_teams.sql
-- ============================================================
create table public.teams (
  id uuid primary key default gen_random_uuid(),
  manager_id uuid not null references public.profiles(id) on delete restrict,
  name text not null,
  logo_url text,
  description text,
  region text,
  discord_server_link text,
  whatsapp_group_link text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint team_name_len check (char_length(name) between 3 and 40)
);
create unique index teams_name_key on public.teams (lower(name));
create unique index teams_one_per_manager on public.teams (manager_id);
create trigger trg_teams_updated before update on public.teams
  for each row execute function public.set_updated_at();

create table public.team_members (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  role public.team_member_role not null default 'main_player',
  slot smallint check (slot between 1 and 5),
  joined_at timestamptz not null default now(),
  unique (player_id),                       -- a player belongs to one team
  unique (team_id, slot),
  constraint main_needs_slot check ((role = 'main_player') = (slot is not null))
);
create index team_members_team_idx on public.team_members(team_id);

create table public.team_invitations (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  invited_player_id uuid references public.profiles(id) on delete cascade,
  invite_code text unique,
  status public.invitation_status not null default 'pending',
  invited_by uuid not null references public.profiles(id),
  expires_at timestamptz not null default now() + interval '7 days',
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint target_or_code check (invited_player_id is not null or invite_code is not null)
);
create index team_invitations_player_idx on public.team_invitations(invited_player_id, status);

create table public.team_social_links (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  platform text not null,
  url text not null check (url ~* '^https?://'),
  created_at timestamptz not null default now(),
  unique (team_id, platform)
);

-- Helpers
create or replace function public.is_team_manager(t uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.teams where id = t and manager_id = uid);
$$;
create or replace function public.is_team_member(t uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.team_members where team_id = t and player_id = uid)
      or public.is_team_manager(t, uid);
$$;

-- Only profiles with account_type = manager may create a team
create or replace function public.enforce_manager_team()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.profiles where id = new.manager_id
                 and account_type = 'manager' and profile_completed) then
    raise exception 'Only completed manager accounts can create teams';
  end if;
  return new;
end $$;
create trigger trg_teams_manager before insert on public.teams
  for each row execute function public.enforce_manager_team();

-- Accept invitation: atomic, server-side; assigns first free slot (max 5 mains)
create or replace function public.accept_team_invitation(p_invitation uuid)
returns void language plpgsql security definer set search_path = public as $$
declare inv public.team_invitations; free_slot smallint;
begin
  select * into inv from public.team_invitations
   where id = p_invitation and invited_player_id = auth.uid() and status = 'pending' for update;
  if not found then raise exception 'Invitation not found'; end if;
  if inv.expires_at < now() then
    update public.team_invitations set status = 'expired' where id = inv.id;
    raise exception 'Invitation expired';
  end if;
  if not exists (select 1 from public.profiles where id = auth.uid() and account_type = 'player') then
    raise exception 'Only player accounts can join teams';
  end if;
  select s into free_slot from generate_series(1,5) s
   where s not in (select slot from public.team_members where team_id = inv.team_id and slot is not null)
   order by s limit 1;
  if free_slot is null then raise exception 'Team roster is full'; end if;
  insert into public.team_members (team_id, player_id, role, slot)
  values (inv.team_id, auth.uid(), 'main_player', free_slot);
  update public.team_invitations set status = 'accepted', responded_at = now() where id = inv.id;
end $$;

create or replace function public.decline_team_invitation(p_invitation uuid)
returns void language sql security definer set search_path = public as $$
  update public.team_invitations set status = 'declined', responded_at = now()
   where id = p_invitation and invited_player_id = auth.uid() and status = 'pending';
$$;

revoke all on function public.accept_team_invitation(uuid), public.decline_team_invitation(uuid) from public;
grant execute on function public.accept_team_invitation(uuid), public.decline_team_invitation(uuid) to authenticated;

-- RLS
alter table public.teams enable row level security;
alter table public.team_members enable row level security;
alter table public.team_invitations enable row level security;
alter table public.team_social_links enable row level security;

create policy teams_select on public.teams for select to authenticated using (true);
create policy teams_insert on public.teams for insert to authenticated with check (manager_id = auth.uid());
create policy teams_update on public.teams for update to authenticated
  using (manager_id = auth.uid()) with check (manager_id = auth.uid());
create policy teams_delete on public.teams for delete to authenticated using (manager_id = auth.uid());
create policy teams_admin on public.teams for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy members_select on public.team_members for select to authenticated
  using (public.is_team_member(team_id) or public.is_admin());
create policy members_manager_write on public.team_members for update to authenticated
  using (public.is_team_manager(team_id)) with check (public.is_team_manager(team_id));
create policy members_manager_delete on public.team_members for delete to authenticated
  using (public.is_team_manager(team_id) or player_id = auth.uid());
-- no client INSERT: joining goes through accept_team_invitation()

create policy inv_select on public.team_invitations for select to authenticated
  using (invited_player_id = auth.uid() or public.is_team_manager(team_id) or public.is_admin());
create policy inv_insert on public.team_invitations for insert to authenticated
  with check (public.is_team_manager(team_id) and invited_by = auth.uid() and status = 'pending');
create policy inv_cancel on public.team_invitations for update to authenticated
  using (public.is_team_manager(team_id)) with check (public.is_team_manager(team_id));

create policy social_select on public.team_social_links for select to authenticated using (true);
create policy social_manager on public.team_social_links for all to authenticated
  using (public.is_team_manager(team_id)) with check (public.is_team_manager(team_id));

-- ============================================================
-- 20260101000004_admin_core.sql
-- ============================================================
-- Admin permissions, permission helper, audit log, active-user helper

create or replace function public.is_active_user(uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = uid and not is_suspended);
$$;

create table public.admin_permissions (
  user_id uuid not null references public.profiles(id) on delete cascade,
  permission text not null check (permission in (
    'manage_users','manage_teams','manage_tournaments','official_tournaments',
    'manage_ads','manage_rewards','manage_reports','send_notifications','view_audit_logs')),
  granted_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  primary key (user_id, permission)
);

-- Super admins implicitly hold every permission
create or replace function public.has_permission(p text, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_super_admin(uid) or exists (
    select 1 from public.admin_permissions ap
    join public.user_roles ur on ur.user_id = ap.user_id
    where ap.user_id = uid and ap.permission = p);
$$;

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  entity text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index audit_logs_created_idx on public.audit_logs(created_at desc);
create index audit_logs_entity_idx on public.audit_logs(entity, entity_id);

create or replace function public.audit_row()
returns trigger language plpgsql security definer set search_path = public as $$
declare j jsonb;
begin
  j := to_jsonb(case when tg_op = 'DELETE' then old else new end);
  insert into public.audit_logs(actor_id, action, entity, entity_id, details)
  values (auth.uid(), tg_op, tg_table_name,
          coalesce(j->>'id', j->>'user_id', j->>'day_number'),
          case when tg_op = 'UPDATE' then jsonb_build_object('old', to_jsonb(old), 'new', j) else j end);
  return null;
end $$;

create trigger trg_audit_user_roles after insert or update or delete on public.user_roles
  for each row execute function public.audit_row();
create trigger trg_audit_admin_permissions after insert or update or delete on public.admin_permissions
  for each row execute function public.audit_row();

alter table public.admin_permissions enable row level security;
alter table public.audit_logs enable row level security;

-- Only super admins manage roles/permissions, never their own
create policy admin_perm_select on public.admin_permissions for select to authenticated
  using (user_id = auth.uid() or public.is_super_admin());
create policy admin_perm_insert on public.admin_permissions for insert to authenticated
  with check (public.is_super_admin() and user_id <> auth.uid());
create policy admin_perm_update on public.admin_permissions for update to authenticated
  using (public.is_super_admin() and user_id <> auth.uid())
  with check (public.is_super_admin() and user_id <> auth.uid());
create policy admin_perm_delete on public.admin_permissions for delete to authenticated
  using (public.is_super_admin() and user_id <> auth.uid());

create policy user_roles_insert on public.user_roles for insert to authenticated
  with check (public.is_super_admin() and user_id <> auth.uid());
create policy user_roles_update on public.user_roles for update to authenticated
  using (public.is_super_admin() and user_id <> auth.uid())
  with check (public.is_super_admin() and user_id <> auth.uid());
create policy user_roles_delete on public.user_roles for delete to authenticated
  using (public.is_super_admin() and user_id <> auth.uid());

create policy audit_select on public.audit_logs for select to authenticated
  using (public.has_permission('view_audit_logs'));
-- no insert/update/delete policies: audit rows are written only by audit_row()
revoke update, delete, truncate on public.audit_logs from authenticated, anon;

-- ============================================================
-- 20260101000005_availability.sql
-- ============================================================
-- Player availability, weekly online schedule (Asia/Dhaka local times), history
create type public.availability_status as enum ('available', 'unavailable', 'offline');
create type public.unavailable_reason as enum ('sick','internet_problem','device_problem','personal_reason','other');

create table public.player_availability (
  player_id uuid primary key references public.profiles(id) on delete cascade,
  status public.availability_status not null default 'offline',
  reason public.unavailable_reason,
  reason_note text check (reason_note is null or char_length(reason_note) <= 200),
  unavailable_until timestamptz,
  updated_at timestamptz not null default now(),
  constraint reason_only_when_unavailable check (reason is null or status = 'unavailable')
);
create trigger trg_availability_updated before update on public.player_availability
  for each row execute function public.set_updated_at();

create table public.player_schedules (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.profiles(id) on delete cascade,
  day_of_week smallint not null check (day_of_week between 0 and 6),  -- 0 = Sunday
  start_time time not null,
  end_time time not null,
  note text,
  created_at timestamptz not null default now(),
  constraint schedule_time_order check (end_time > start_time),
  unique (player_id, day_of_week, start_time)
);

create table public.availability_history (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.profiles(id) on delete cascade,
  status public.availability_status not null,
  reason public.unavailable_reason,
  reason_note text,
  changed_at timestamptz not null default now()
);
create index availability_history_player_idx on public.availability_history(player_id, changed_at desc);

create or replace function public.log_availability()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status or new.reason is distinct from old.reason then
    insert into public.availability_history(player_id, status, reason, reason_note)
    values (new.player_id, new.status, new.reason, new.reason_note);
  end if;
  return new;
end $$;
create trigger trg_availability_log after insert or update on public.player_availability
  for each row execute function public.log_availability();

-- Relationship helpers
create or replace function public.is_manager_of_player(p uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.team_members tm join public.teams t on t.id = tm.team_id
                 where tm.player_id = p and t.manager_id = uid);
$$;
create or replace function public.same_team(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.team_members x join public.team_members y on x.team_id = y.team_id
                 where x.player_id = a and y.player_id = b)
      or public.is_manager_of_player(a, b) or public.is_manager_of_player(b, a);
$$;

alter table public.player_availability enable row level security;
alter table public.player_schedules enable row level security;
alter table public.availability_history enable row level security;

create policy avail_select on public.player_availability for select to authenticated
  using (player_id = auth.uid() or public.same_team(player_id, auth.uid()) or public.is_admin());
create policy avail_insert on public.player_availability for insert to authenticated
  with check (player_id = auth.uid());
create policy avail_update on public.player_availability for update to authenticated
  using (player_id = auth.uid()) with check (player_id = auth.uid());

create policy psched_select on public.player_schedules for select to authenticated
  using (player_id = auth.uid() or public.same_team(player_id, auth.uid()) or public.is_admin());
create policy psched_write on public.player_schedules for all to authenticated
  using (player_id = auth.uid()) with check (player_id = auth.uid());

create policy ahist_select on public.availability_history for select to authenticated
  using (player_id = auth.uid() or public.is_manager_of_player(player_id) or public.is_admin());

-- ============================================================
-- 20260101000006_notifications.sql
-- ============================================================
-- Notifications, preferences, push tokens, de-duplicated notify() helper
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  title text not null,
  body text,
  data jsonb not null default '{}'::jsonb,
  dedupe_key text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index notifications_dedupe on public.notifications(user_id, dedupe_key) where dedupe_key is not null;
create index notifications_user_idx on public.notifications(user_id, created_at desc);

create table public.notification_preferences (
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  in_app boolean not null default true,
  push boolean not null default true,
  primary key (user_id, type)
);

create table public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text not null check (platform in ('android','ios','web')),
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create index push_tokens_user_idx on public.push_tokens(user_id);

-- Internal only: clients must never create notifications for others.
-- Push delivery: attach a Database Webhook on notifications INSERT to an Edge Function (later phase).
create or replace function public.notify(p_user uuid, p_type text, p_title text, p_body text,
                                         p_data jsonb default '{}'::jsonb, p_dedupe text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.notification_preferences
             where user_id = p_user and type = p_type and not in_app) then
    return;
  end if;
  insert into public.notifications(user_id, type, title, body, data, dedupe_key)
  values (p_user, p_type, p_title, p_body, coalesce(p_data, '{}'::jsonb), p_dedupe)
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
end $$;
revoke all on function public.notify(uuid,text,text,text,jsonb,text) from public, anon, authenticated;

alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.push_tokens enable row level security;

create policy notif_select on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notif_update on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notif_delete on public.notifications for delete to authenticated using (user_id = auth.uid());
revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;   -- clients may only mark as read

create policy notifpref_own on public.notification_preferences for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy pushtok_own on public.push_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Team invitation notifications
create or replace function public.trg_notify_invitation()
returns trigger language plpgsql security definer set search_path = public as $$
declare tname text; pname text;
begin
  select name into tname from public.teams where id = new.team_id;
  if tg_op = 'INSERT' and new.invited_player_id is not null then
    perform public.notify(new.invited_player_id, 'team_invitation', 'Team invitation',
      coalesce(tname,'A team') || ' invited you to join.',
      jsonb_build_object('invitation_id', new.id, 'team_id', new.team_id), 'inv:' || new.id);
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
    select coalesce(gaming_name, username::text) into pname from public.profiles where id = new.invited_player_id;
    perform public.notify(new.invited_by, 'invitation_accepted', 'Invitation accepted',
      coalesce(pname,'A player') || ' joined ' || coalesce(tname,'your team') || '.',
      jsonb_build_object('team_id', new.team_id), 'invacc:' || new.id);
  end if;
  return null;
end $$;
create trigger trg_invitation_notify after insert or update on public.team_invitations
  for each row execute function public.trg_notify_invitation();

-- Availability change -> notify the team manager
create or replace function public.trg_notify_availability()
returns trigger language plpgsql security definer set search_path = public as $$
declare mgr uuid; pname text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return null; end if;
  select t.manager_id into mgr from public.team_members tm join public.teams t on t.id = tm.team_id
   where tm.player_id = new.player_id;
  if mgr is null then return null; end if;
  select coalesce(gaming_name, username::text) into pname from public.profiles where id = new.player_id;
  perform public.notify(mgr, 'availability_changed', 'Player availability changed',
    coalesce(pname,'A player') || ' is now ' || new.status::text || '.',
    jsonb_build_object('player_id', new.player_id, 'status', new.status),
    'av:' || new.player_id || ':' || (extract(epoch from new.updated_at) * 1000)::bigint);
  return null;
end $$;
create trigger trg_availability_notify after insert or update on public.player_availability
  for each row execute function public.trg_notify_availability();

-- ============================================================
-- 20260101000007_tournaments.sql
-- ============================================================
-- Tournaments, stages, schedules, registrations, lineups, participants, credentials, results,
-- automatic personal schedules. All timestamps UTC; display timezone is Asia/Dhaka.
create type public.match_category as enum ('battle_royale','clash_squad','casual','sniper','custom','championship');
create type public.tournament_format as enum ('qualifier','quarter_final','semi_final','grand_final','league','knockout','championship');
create type public.tournament_status as enum ('draft','published','registration_closed','ongoing','completed','cancelled');
create type public.registration_status as enum ('pending','payment_pending','confirmed','rejected','cancelled');
create type public.room_method as enum ('room_credentials','external_links');

create table public.tournaments (
  id uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  is_official boolean not null default false,
  banner_url text,
  name text not null check (char_length(name) between 3 and 80),
  game text not null default 'Garena Free Fire',
  category public.match_category not null,
  format public.tournament_format not null,
  match_at timestamptz not null,
  registration_deadline timestamptz not null,
  entry_fee numeric(10,2) not null default 0 check (entry_fee >= 0),
  prize_pool numeric(12,2) not null default 0 check (prize_pool >= 0),
  prize_info text,
  max_slots integer not null check (max_slots between 2 and 1000),
  rules text,
  description text,
  organizer_info text,
  status public.tournament_status not null default 'draft',
  room_method public.room_method,
  winner_announcement text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint deadline_before_match check (registration_deadline <= match_at),
  constraint official_free check (not is_official or entry_fee = 0)
);
create index tournaments_status_match_idx on public.tournaments(status, match_at);
create index tournaments_organizer_idx on public.tournaments(organizer_id);
create index tournaments_official_idx on public.tournaments(is_official) where is_official;

create table public.tournament_stages (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  name text not null,
  format public.tournament_format not null,
  stage_order smallint not null check (stage_order >= 1),
  starts_at timestamptz,
  unique (tournament_id, stage_order)
);

create table public.tournament_schedules (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  stage_id uuid references public.tournament_stages(id) on delete set null,
  title text not null,
  match_at timestamptz not null,
  notes text,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index one_primary_schedule on public.tournament_schedules(tournament_id) where is_primary;
create index tournament_schedules_idx on public.tournament_schedules(tournament_id, match_at);

create table public.tournament_registrations (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  registered_by uuid not null references public.profiles(id),
  status public.registration_status not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index one_active_registration on public.tournament_registrations(tournament_id, team_id)
  where status not in ('rejected','cancelled');
create index registrations_team_idx on public.tournament_registrations(team_id);

create table public.tournament_lineups (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references public.tournament_registrations(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('main','substitute')),
  unique (registration_id, player_id)
);
create unique index one_substitute on public.tournament_lineups(registration_id) where role = 'substitute';

create table public.tournament_participants (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  registration_id uuid not null references public.tournament_registrations(id) on delete cascade,
  participant_role text not null check (participant_role in ('manager','main','substitute')),
  created_at timestamptz not null default now(),
  unique (tournament_id, user_id)
);
create index participants_user_idx on public.tournament_participants(user_id);

create table public.tournament_room_credentials (
  tournament_id uuid primary key references public.tournaments(id) on delete cascade,
  room_id text,
  room_password text,
  room_opens_at timestamptz,
  instructions text,
  whatsapp_link text check (whatsapp_link is null or whatsapp_link ~* '^https?://'),
  discord_link text check (discord_link is null or discord_link ~* '^https?://'),
  telegram_link text check (telegram_link is null or telegram_link ~* '^https?://'),
  updated_at timestamptz not null default now()
);

create table public.tournament_results (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  placement integer not null check (placement >= 1),
  points integer not null default 0,
  kills integer not null default 0 check (kills >= 0),
  published boolean not null default false,
  created_at timestamptz not null default now(),
  unique (tournament_id, team_id)
);

-- Personal "My Schedule" entries (auto-created) and change history
create table public.user_schedule_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  schedule_id uuid not null references public.tournament_schedules(id) on delete cascade,
  participant_role text not null check (participant_role in ('manager','main','substitute')),
  starts_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, schedule_id)
);
create index schedule_entries_user_idx on public.user_schedule_entries(user_id, starts_at);

create table public.schedule_change_history (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  schedule_id uuid references public.tournament_schedules(id) on delete cascade,
  old_starts_at timestamptz,
  new_starts_at timestamptz not null,
  changed_by uuid,
  created_at timestamptz not null default now()
);

-- ---------- helpers ----------
create or replace function public.can_manage_tournament(t uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tournaments where id = t
                 and (organizer_id = uid or public.has_permission('manage_tournaments', uid)));
$$;
create or replace function public.is_tournament_participant(t uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tournament_participants where tournament_id = t and user_id = uid);
$$;
create or replace function public.reg_visible(reg uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tournament_registrations r where r.id = reg and (
    public.is_team_manager(r.team_id, uid)
    or public.can_manage_tournament(r.tournament_id, uid)
    or exists (select 1 from public.tournament_lineups l where l.registration_id = r.id and l.player_id = uid)));
$$;

-- ---------- tournament triggers ----------
create or replace function public.trg_tournament_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    if new.is_official then
      if not public.has_permission('official_tournaments') then
        raise exception 'Only authorized admins can publish official tournaments';
      end if;
    elsif not exists (select 1 from public.profiles where id = auth.uid()
                      and account_type = 'manager' and profile_completed and not is_suspended) then
      raise exception 'Only manager accounts can create tournaments';
    end if;
  end if;
  return new;
end $$;
create trigger trg_tournaments_before_insert before insert on public.tournaments
  for each row execute function public.trg_tournament_before_insert();

create or replace function public.trg_tournament_before_update()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.organizer_id := old.organizer_id;
  new.is_official := old.is_official;
  new.updated_at := now();
  if auth.uid() is not null and old.is_official and not public.has_permission('manage_tournaments') then
    raise exception 'Only authorized admins can change official tournaments';
  end if;
  return new;
end $$;
create trigger trg_tournaments_before_update before update on public.tournaments
  for each row execute function public.trg_tournament_before_update();

create or replace function public.trg_tournament_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.tournament_schedules(tournament_id, title, match_at, is_primary)
  values (new.id, new.name, new.match_at, true);
  return null;
end $$;
create trigger trg_tournaments_after_insert after insert on public.tournaments
  for each row execute function public.trg_tournament_after_insert();

create or replace function public.trg_tournament_after_update()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.match_at is distinct from old.match_at then
    update public.tournament_schedules set match_at = new.match_at, title = new.name
     where tournament_id = new.id and is_primary;
  end if;
  return null;
end $$;
create trigger trg_tournaments_after_update after update on public.tournaments
  for each row execute function public.trg_tournament_after_update();

create trigger trg_audit_tournaments after insert or update or delete on public.tournaments
  for each row execute function public.audit_row();
create trigger trg_schedules_updated before update on public.tournament_schedules
  for each row execute function public.set_updated_at();
create trigger trg_registrations_updated before update on public.tournament_registrations
  for each row execute function public.set_updated_at();
create trigger trg_credentials_updated before update on public.tournament_room_credentials
  for each row execute function public.set_updated_at();

-- ---------- schedule automation ----------
create or replace function public.add_user_schedule(p_user uuid, p_tournament uuid, p_role text)
returns void language sql security definer set search_path = public as $$
  insert into public.user_schedule_entries(user_id, tournament_id, schedule_id, participant_role, starts_at)
  select p_user, s.tournament_id, s.id, p_role, s.match_at
    from public.tournament_schedules s where s.tournament_id = p_tournament
  on conflict (user_id, schedule_id) do update set participant_role = excluded.participant_role;
$$;

create or replace function public.trg_schedule_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.user_schedule_entries(user_id, tournament_id, schedule_id, participant_role, starts_at)
  select p.user_id, new.tournament_id, new.id, p.participant_role, new.match_at
    from public.tournament_participants p where p.tournament_id = new.tournament_id
  on conflict do nothing;
  return null;
end $$;
create trigger trg_schedules_after_insert after insert on public.tournament_schedules
  for each row execute function public.trg_schedule_after_insert();

create or replace function public.trg_schedule_after_update()
returns trigger language plpgsql security definer set search_path = public as $$
declare kind text; msg text;
begin
  if new.match_at is distinct from old.match_at then
    update public.user_schedule_entries set starts_at = new.match_at, updated_at = now()
     where schedule_id = new.id;
    insert into public.schedule_change_history(tournament_id, schedule_id, old_starts_at, new_starts_at, changed_by)
    values (new.tournament_id, new.id, old.match_at, new.match_at, auth.uid());
    kind := case when (old.match_at at time zone 'Asia/Dhaka')::date <> (new.match_at at time zone 'Asia/Dhaka')::date
                 then 'match_date_changed' else 'match_time_changed' end;
    msg := 'New time: ' || to_char(new.match_at at time zone 'Asia/Dhaka', 'DD Mon YYYY HH12:MI AM') || ' (Dhaka)';
    perform public.notify(p.user_id, kind, 'Match schedule updated', msg,
              jsonb_build_object('tournament_id', new.tournament_id, 'schedule_id', new.id),
              'sch:' || new.id || ':' || extract(epoch from new.match_at)::bigint)
       from public.tournament_participants p where p.tournament_id = new.tournament_id;
  end if;
  return null;
end $$;
create trigger trg_schedules_after_update after update on public.tournament_schedules
  for each row execute function public.trg_schedule_after_update();

-- ---------- registration logic (server-side only) ----------
create or replace function public.assert_valid_lineup(p_team uuid, p_main uuid[], p_sub uuid)
returns void language plpgsql security definer set search_path = public as $$
declare pid uuid;
begin
  if coalesce(array_length(p_main, 1), 0) not between 1 and 5 then
    raise exception 'Select 1 to 5 main players';
  end if;
  if (select count(distinct x) from unnest(p_main) x) <> array_length(p_main, 1) then
    raise exception 'Duplicate players in lineup';
  end if;
  if p_sub is not null and p_sub = any(p_main) then
    raise exception 'Substitute must differ from main players';
  end if;
  for pid in select unnest(p_main) union select p_sub where p_sub is not null loop
    if not exists (select 1 from public.team_members where team_id = p_team and player_id = pid) then
      raise exception 'Every selected player must belong to the team';
    end if;
  end loop;
end $$;

create or replace function public.remove_registration_participants(p_reg uuid)
returns void language plpgsql security definer set search_path = public as $$
declare tid uuid;
begin
  select tournament_id into tid from public.tournament_registrations where id = p_reg;
  with removed as (delete from public.tournament_participants where registration_id = p_reg returning user_id)
  delete from public.user_schedule_entries e using removed r
   where e.user_id = r.user_id and e.tournament_id = tid;
end $$;

create or replace function public.sync_registration_participants(p_reg uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r public.tournament_registrations; mgr uuid; tname text; u record;
begin
  select * into r from public.tournament_registrations where id = p_reg;
  select manager_id into mgr from public.teams where id = r.team_id;
  select name into tname from public.tournaments where id = r.tournament_id;

  with removed as (
    delete from public.tournament_participants tp
     where tp.registration_id = p_reg
       and tp.user_id not in (select mgr union select player_id from public.tournament_lineups where registration_id = p_reg)
    returning tp.user_id)
  delete from public.user_schedule_entries e using removed x
   where e.user_id = x.user_id and e.tournament_id = r.tournament_id;

  insert into public.tournament_participants(tournament_id, user_id, team_id, registration_id, participant_role)
  select r.tournament_id, mgr, r.team_id, p_reg, 'manager'
  union all
  select r.tournament_id, l.player_id, r.team_id, p_reg,
         case l.role when 'main' then 'main' else 'substitute' end
    from public.tournament_lineups l where l.registration_id = p_reg
  on conflict (tournament_id, user_id) do update
    set participant_role = excluded.participant_role, registration_id = excluded.registration_id, team_id = excluded.team_id;

  for u in select user_id, participant_role from public.tournament_participants where registration_id = p_reg loop
    perform public.add_user_schedule(u.user_id, r.tournament_id, u.participant_role);
    perform public.notify(u.user_id, 'tournament_registration', 'Tournament registration confirmed',
      'Your team is registered for ' || coalesce(tname, 'the tournament') || '. The match is in My Schedule.',
      jsonb_build_object('tournament_id', r.tournament_id, 'registration_id', p_reg),
      'reg:' || p_reg || ':' || u.user_id);
  end loop;
end $$;

create or replace function public.register_team_for_tournament(
  p_tournament uuid, p_team uuid, p_main uuid[], p_substitute uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare t public.tournaments; reg uuid; pid uuid; taken int; st public.registration_status;
begin
  if auth.uid() is null then raise exception 'Not authenticated'; end if;
  if not public.is_active_user() then raise exception 'Account suspended'; end if;
  if not public.is_team_manager(p_team) then raise exception 'Only the team manager can register the team'; end if;
  select * into t from public.tournaments where id = p_tournament for update;
  if not found or t.status <> 'published' then raise exception 'Tournament is not open for registration'; end if;
  if now() > t.registration_deadline then raise exception 'Registration deadline has passed'; end if;
  perform public.assert_valid_lineup(p_team, p_main, p_substitute);
  if exists (select 1 from public.tournament_registrations
             where tournament_id = p_tournament and team_id = p_team and status not in ('rejected','cancelled')) then
    raise exception 'Team is already registered';
  end if;
  select count(*) into taken from public.tournament_registrations
   where tournament_id = p_tournament and status in ('pending','payment_pending','confirmed');
  if taken >= t.max_slots then raise exception 'Tournament is full'; end if;

  st := case when t.entry_fee > 0 then 'payment_pending' else 'confirmed' end;
  insert into public.tournament_registrations(tournament_id, team_id, registered_by, status)
  values (p_tournament, p_team, auth.uid(), st) returning id into reg;
  foreach pid in array p_main loop
    insert into public.tournament_lineups(registration_id, player_id, role) values (reg, pid, 'main');
  end loop;
  if p_substitute is not null then
    insert into public.tournament_lineups(registration_id, player_id, role) values (reg, p_substitute, 'substitute');
  end if;
  if st = 'confirmed' then perform public.sync_registration_participants(reg); end if;
  return reg;
end $$;

create or replace function public.update_lineup(p_reg uuid, p_main uuid[], p_substitute uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare r public.tournament_registrations; t public.tournaments; pid uuid;
begin
  select * into r from public.tournament_registrations where id = p_reg for update;
  if not found or not public.is_team_manager(r.team_id) then raise exception 'Not allowed'; end if;
  if r.status not in ('payment_pending','confirmed') then raise exception 'Registration is not active'; end if;
  select * into t from public.tournaments where id = r.tournament_id;
  if now() > t.registration_deadline then raise exception 'Lineup is locked after the registration deadline'; end if;
  perform public.assert_valid_lineup(r.team_id, p_main, p_substitute);
  delete from public.tournament_lineups where registration_id = p_reg;
  foreach pid in array p_main loop
    insert into public.tournament_lineups(registration_id, player_id, role) values (p_reg, pid, 'main');
  end loop;
  if p_substitute is not null then
    insert into public.tournament_lineups(registration_id, player_id, role) values (p_reg, p_substitute, 'substitute');
  end if;
  if r.status = 'confirmed' then perform public.sync_registration_participants(p_reg); end if;
end $$;

create or replace function public.cancel_registration(p_reg uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r public.tournament_registrations; t public.tournaments;
begin
  select * into r from public.tournament_registrations where id = p_reg for update;
  if not found or not public.is_team_manager(r.team_id) then raise exception 'Not allowed'; end if;
  select * into t from public.tournaments where id = r.tournament_id;
  if now() > t.registration_deadline then raise exception 'Cannot cancel after the registration deadline'; end if;
  perform public.remove_registration_participants(p_reg);
  update public.tournament_registrations set status = 'cancelled' where id = p_reg;
end $$;

create or replace function public.reject_registration(p_reg uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare r public.tournament_registrations; mgr uuid;
begin
  select * into r from public.tournament_registrations where id = p_reg for update;
  if not found or not public.can_manage_tournament(r.tournament_id) then raise exception 'Not allowed'; end if;
  perform public.remove_registration_participants(p_reg);
  update public.tournament_registrations set status = 'rejected' where id = p_reg;
  select manager_id into mgr from public.teams where id = r.team_id;
  perform public.notify(mgr, 'registration_rejected', 'Registration rejected',
    coalesce(p_reason, 'Your tournament registration was rejected.'),
    jsonb_build_object('tournament_id', r.tournament_id), 'rej:' || p_reg);
end $$;

-- Paid registrations are confirmed only by the backend after payment verification (service role)
create or replace function public.confirm_registration(p_reg uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.tournament_registrations set status = 'confirmed' where id = p_reg and status = 'payment_pending';
  if not found then raise exception 'Registration is not awaiting payment'; end if;
  perform public.sync_registration_participants(p_reg);
end $$;

revoke all on function public.add_user_schedule(uuid,uuid,text),
  public.assert_valid_lineup(uuid,uuid[],uuid),
  public.remove_registration_participants(uuid),
  public.sync_registration_participants(uuid),
  public.confirm_registration(uuid) from public, anon, authenticated;
grant execute on function public.confirm_registration(uuid) to service_role;
revoke all on function public.register_team_for_tournament(uuid,uuid,uuid[],uuid),
  public.update_lineup(uuid,uuid[],uuid), public.cancel_registration(uuid),
  public.reject_registration(uuid,text) from public, anon;

-- ---------- credential / result notifications ----------
create or replace function public.trg_credentials_notify()
returns trigger language plpgsql security definer set search_path = public as $$
declare key text; room_changed boolean; links_changed boolean;
begin
  key := extract(epoch from new.updated_at)::bigint::text;
  if tg_op = 'INSERT' then
    room_changed := new.room_id is not null or new.room_password is not null;
    links_changed := new.whatsapp_link is not null or new.discord_link is not null or new.telegram_link is not null;
  else
    room_changed := new.room_id is distinct from old.room_id or new.room_password is distinct from old.room_password;
    links_changed := new.whatsapp_link is distinct from old.whatsapp_link
                  or new.discord_link is distinct from old.discord_link
                  or new.telegram_link is distinct from old.telegram_link;
  end if;
  if room_changed and new.room_id is not null then
    perform public.notify(p.user_id, 'room_credentials', 'Room ID and password published',
      'Room details are available on the tournament page.',
      jsonb_build_object('tournament_id', new.tournament_id), 'room:' || new.tournament_id || ':' || key)
    from public.tournament_participants p where p.tournament_id = new.tournament_id;
  end if;
  if links_changed and (new.whatsapp_link is not null or new.discord_link is not null or new.telegram_link is not null) then
    perform public.notify(p.user_id, 'group_link_update', 'Group link updated',
      'Join the tournament group from the tournament page.',
      jsonb_build_object('tournament_id', new.tournament_id), 'link:' || new.tournament_id || ':' || key)
    from public.tournament_participants p where p.tournament_id = new.tournament_id;
  end if;
  return null;
end $$;
create trigger trg_credentials_notify after insert or update on public.tournament_room_credentials
  for each row execute function public.trg_credentials_notify();

create or replace function public.trg_results_notify()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.published and (tg_op = 'INSERT' or not old.published) then
    perform public.notify(p.user_id, 'tournament_result', 'Tournament result published',
      'Your team finished #' || new.placement || '.',
      jsonb_build_object('tournament_id', new.tournament_id), 'res:' || new.id)
    from public.tournament_participants p where p.tournament_id = new.tournament_id and p.team_id = new.team_id;
  end if;
  return null;
end $$;
create trigger trg_results_notify after insert or update on public.tournament_results
  for each row execute function public.trg_results_notify();

-- ---------- RLS ----------
alter table public.tournaments enable row level security;
alter table public.tournament_stages enable row level security;
alter table public.tournament_schedules enable row level security;
alter table public.tournament_registrations enable row level security;
alter table public.tournament_lineups enable row level security;
alter table public.tournament_participants enable row level security;
alter table public.tournament_room_credentials enable row level security;
alter table public.tournament_results enable row level security;
alter table public.user_schedule_entries enable row level security;
alter table public.schedule_change_history enable row level security;

create policy tournaments_select on public.tournaments for select to authenticated
  using (status <> 'draft' or organizer_id = auth.uid() or public.has_permission('manage_tournaments'));
create policy tournaments_insert on public.tournaments for insert to authenticated
  with check (organizer_id = auth.uid());
create policy tournaments_update on public.tournaments for update to authenticated
  using (organizer_id = auth.uid() or public.has_permission('manage_tournaments'))
  with check (organizer_id = auth.uid() or public.has_permission('manage_tournaments'));
create policy tournaments_delete on public.tournaments for delete to authenticated
  using ((organizer_id = auth.uid() and status = 'draft') or public.has_permission('manage_tournaments'));

-- stages / schedules: visibility follows the tournament's own RLS
create policy stages_select on public.tournament_stages for select to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id));
create policy stages_write on public.tournament_stages for all to authenticated
  using (public.can_manage_tournament(tournament_id)) with check (public.can_manage_tournament(tournament_id));
create policy sched_select on public.tournament_schedules for select to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id));
create policy sched_insert on public.tournament_schedules for insert to authenticated
  with check (public.can_manage_tournament(tournament_id) and not is_primary);
create policy sched_update on public.tournament_schedules for update to authenticated
  using (public.can_manage_tournament(tournament_id) and not is_primary)
  with check (public.can_manage_tournament(tournament_id) and not is_primary);
create policy sched_delete on public.tournament_schedules for delete to authenticated
  using (public.can_manage_tournament(tournament_id) and not is_primary);

-- registrations & lineups are read-only for clients; all writes go through the functions above
create policy reg_select on public.tournament_registrations for select to authenticated
  using (public.reg_visible(id));
create policy lineup_select on public.tournament_lineups for select to authenticated
  using (public.reg_visible(registration_id));
create policy participants_select on public.tournament_participants for select to authenticated
  using (user_id = auth.uid() or public.is_tournament_participant(tournament_id)
         or public.can_manage_tournament(tournament_id));

-- Room credentials / group links: only registered participants, organizer, authorized admins
create policy cred_select on public.tournament_room_credentials for select to authenticated
  using (public.can_manage_tournament(tournament_id) or public.is_tournament_participant(tournament_id));
create policy cred_write on public.tournament_room_credentials for all to authenticated
  using (public.can_manage_tournament(tournament_id)) with check (public.can_manage_tournament(tournament_id));

create policy results_select on public.tournament_results for select to authenticated
  using (published or public.can_manage_tournament(tournament_id));
create policy results_write on public.tournament_results for all to authenticated
  using (public.can_manage_tournament(tournament_id)) with check (public.can_manage_tournament(tournament_id));

create policy entries_select on public.user_schedule_entries for select to authenticated
  using (user_id = auth.uid());
create policy history_select on public.schedule_change_history for select to authenticated
  using (public.can_manage_tournament(tournament_id) or public.is_tournament_participant(tournament_id));

-- ============================================================
-- 20260101000008_chat.sql
-- ============================================================
-- Private manager chat, team group chat, tournament chat. Private messages are never admin-readable;
-- moderation works from snapshots created by report_message().
create table public.private_conversations (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  manager_id uuid not null references public.profiles(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  unique (manager_id, player_id),
  check (manager_id <> player_id)
);
create table public.private_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.private_conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (char_length(body) <= 2000),
  image_url text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (body is not null or image_url is not null)
);
create index private_messages_conv_idx on public.private_messages(conversation_id, created_at desc);

create table public.team_conversations (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null unique references public.teams(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.team_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.team_conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (char_length(body) <= 2000),
  image_url text,
  created_at timestamptz not null default now(),
  check (body is not null or image_url is not null)
);
create index team_messages_conv_idx on public.team_messages(conversation_id, created_at desc);

create table public.tournament_conversations (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null unique references public.tournaments(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table public.tournament_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.tournament_conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (char_length(body) <= 2000),
  image_url text,
  created_at timestamptz not null default now(),
  check (body is not null or image_url is not null)
);
create index tournament_messages_conv_idx on public.tournament_messages(conversation_id, created_at desc);

create table public.chat_read_state (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('team','tournament')),
  conversation_id uuid not null,
  last_read_at timestamptz not null default now(),
  primary key (user_id, kind, conversation_id)
);

-- access helpers
create or replace function public.can_access_private_conversation(conv uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.private_conversations where id = conv and uid in (manager_id, player_id));
$$;
create or replace function public.can_access_team_conversation(conv uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.team_conversations c where c.id = conv and public.is_team_member(c.team_id, uid));
$$;
create or replace function public.can_access_tournament_conversation(conv uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.tournament_conversations c where c.id = conv
    and (public.is_tournament_participant(c.tournament_id, uid) or public.can_manage_tournament(c.tournament_id, uid)));
$$;
create or replace function public.safe_uuid(v text)
returns uuid language plpgsql immutable as $$
begin return v::uuid; exception when others then return null; end $$;
create or replace function public.can_access_chat(kind text, conv uuid, uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select case kind
    when 'private' then public.can_access_private_conversation(conv, uid)
    when 'team' then public.can_access_team_conversation(conv, uid)
    when 'tournament' then public.can_access_tournament_conversation(conv, uid)
    else false end;
$$;

-- auto-create group conversations
create or replace function public.trg_team_conversation()
returns trigger language plpgsql security definer set search_path = public as $$
begin insert into public.team_conversations(team_id) values (new.id); return null; end $$;
create trigger trg_teams_conversation after insert on public.teams
  for each row execute function public.trg_team_conversation();
create or replace function public.trg_tournament_conversation()
returns trigger language plpgsql security definer set search_path = public as $$
begin insert into public.tournament_conversations(tournament_id) values (new.id); return null; end $$;
create trigger trg_tournaments_conversation after insert on public.tournaments
  for each row execute function public.trg_tournament_conversation();

-- Manager <-> player private chat (only inside the same team)
create or replace function public.get_or_create_private_conversation(p_other uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare mgr uuid; pl uuid; tid uuid; conv uuid;
begin
  if auth.uid() is null or not public.is_active_user() then raise exception 'Not allowed'; end if;
  select t.id into tid from public.teams t where t.manager_id = auth.uid()
     and exists (select 1 from public.team_members m where m.team_id = t.id and m.player_id = p_other);
  if found then mgr := auth.uid(); pl := p_other;
  else
    select t.id into tid from public.teams t
     where t.manager_id = p_other
       and exists (select 1 from public.team_members m where m.team_id = t.id and m.player_id = auth.uid());
    if not found then raise exception 'Private chat is only available between a manager and their team players'; end if;
    mgr := p_other; pl := auth.uid();
  end if;
  insert into public.private_conversations(team_id, manager_id, player_id) values (tid, mgr, pl)
  on conflict (manager_id, player_id) do nothing;
  select id into conv from public.private_conversations where manager_id = mgr and player_id = pl;
  return conv;
end $$;

create or replace function public.mark_private_messages_read(p_conv uuid)
returns void language sql security definer set search_path = public as $$
  update public.private_messages set read_at = now()
   where conversation_id = p_conv and sender_id <> auth.uid() and read_at is null
     and public.can_access_private_conversation(p_conv);
$$;

create or replace function public.mark_chat_read(p_kind text, p_conv uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_kind = 'private' then perform public.mark_private_messages_read(p_conv); return; end if;
  if not public.can_access_chat(p_kind, p_conv) then raise exception 'Not allowed'; end if;
  insert into public.chat_read_state(user_id, kind, conversation_id, last_read_at)
  values (auth.uid(), p_kind, p_conv, now())
  on conflict (user_id, kind, conversation_id) do update set last_read_at = now();
end $$;

create or replace function public.unread_count(p_kind text, p_conv uuid)
returns integer language plpgsql stable security definer set search_path = public as $$
declare n integer;
begin
  if not public.can_access_chat(p_kind, p_conv) then return 0; end if;
  if p_kind = 'private' then
    select count(*) into n from public.private_messages where conversation_id = p_conv and sender_id <> auth.uid() and read_at is null;
  elsif p_kind = 'team' then
    select count(*) into n from public.team_messages m where m.conversation_id = p_conv and m.sender_id <> auth.uid()
      and m.created_at > coalesce((select last_read_at from public.chat_read_state where user_id = auth.uid() and kind = 'team' and conversation_id = p_conv), '-infinity');
  else
    select count(*) into n from public.tournament_messages m where m.conversation_id = p_conv and m.sender_id <> auth.uid()
      and m.created_at > coalesce((select last_read_at from public.chat_read_state where user_id = auth.uid() and kind = 'tournament' and conversation_id = p_conv), '-infinity');
  end if;
  return n;
end $$;

create or replace function public.trg_private_message_after()
returns trigger language plpgsql security definer set search_path = public as $$
declare c public.private_conversations; recipient uuid; sname text;
begin
  select * into c from public.private_conversations where id = new.conversation_id;
  update public.private_conversations set last_message_at = new.created_at where id = c.id;
  recipient := case when new.sender_id = c.manager_id then c.player_id else c.manager_id end;
  select coalesce(gaming_name, username::text) into sname from public.profiles where id = new.sender_id;
  perform public.notify(recipient, 'new_message', 'New message from ' || coalesce(sname, 'your team'),
    left(coalesce(new.body, 'Sent an image'), 80),
    jsonb_build_object('conversation_id', c.id), 'pm:' || new.id);
  return null;
end $$;
create trigger trg_private_messages_after after insert on public.private_messages
  for each row execute function public.trg_private_message_after();

-- RLS
alter table public.private_conversations enable row level security;
alter table public.private_messages enable row level security;
alter table public.team_conversations enable row level security;
alter table public.team_messages enable row level security;
alter table public.tournament_conversations enable row level security;
alter table public.tournament_messages enable row level security;
alter table public.chat_read_state enable row level security;

create policy pconv_select on public.private_conversations for select to authenticated
  using (auth.uid() in (manager_id, player_id));
create policy pmsg_select on public.private_messages for select to authenticated
  using (public.can_access_private_conversation(conversation_id));
create policy pmsg_insert on public.private_messages for insert to authenticated
  with check (sender_id = auth.uid() and read_at is null and public.is_active_user()
              and public.can_access_private_conversation(conversation_id));

create policy tconv_select on public.team_conversations for select to authenticated
  using (public.can_access_team_conversation(id));
create policy tmsg_select on public.team_messages for select to authenticated
  using (public.can_access_team_conversation(conversation_id));
create policy tmsg_insert on public.team_messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_active_user() and public.can_access_team_conversation(conversation_id));

create policy tourconv_select on public.tournament_conversations for select to authenticated
  using (public.can_access_tournament_conversation(id));
create policy tourmsg_select on public.tournament_messages for select to authenticated
  using (public.can_access_tournament_conversation(conversation_id));
create policy tourmsg_insert on public.tournament_messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_active_user() and public.can_access_tournament_conversation(conversation_id));

create policy readstate_own on public.chat_read_state for select to authenticated using (user_id = auth.uid());

revoke all on function public.get_or_create_private_conversation(uuid), public.mark_private_messages_read(uuid),
  public.mark_chat_read(text,uuid), public.unread_count(text,uuid) from public, anon;

-- Realtime (RLS is enforced for Realtime subscriptions)
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.private_messages, public.team_messages,
      public.tournament_messages, public.notifications;
  end if;
end $$;

-- ============================================================
-- 20260101000009_rewards_and_ads.sql
-- ============================================================
-- Wallet, daily rewards (backend-validated), advertisements, sponsored tournaments, rewarded ads
create table public.user_wallets (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  coins bigint not null default 0 check (coins >= 0),
  points bigint not null default 0 check (points >= 0),
  updated_at timestamptz not null default now()
);

create table public.daily_rewards (
  day_number smallint primary key check (day_number between 1 and 7),
  coins integer not null default 0 check (coins >= 0),
  points integer not null default 0 check (points >= 0),
  gift text
);
insert into public.daily_rewards(day_number, coins, points, gift) values
  (1, 10, 5, null), (2, 15, 5, null), (3, 20, 10, null), (4, 25, 10, null),
  (5, 30, 15, null), (6, 40, 20, null), (7, 60, 30, 'Special gift')
on conflict do nothing;

create table public.reward_claims (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  claim_date date not null,                      -- Asia/Dhaka calendar day
  day_number smallint not null check (day_number between 1 and 7),
  streak integer not null check (streak >= 1),
  coins integer not null, points integer not null, gift text,
  created_at timestamptz not null default now(),
  unique (user_id, claim_date)
);

create table public.reward_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('daily_claim','ad_reward','admin_grant','admin_deduct')),
  coins integer not null default 0,
  points integer not null default 0,
  ref_id uuid,
  note text,
  created_at timestamptz not null default now()
);
create index reward_tx_user_idx on public.reward_transactions(user_id, created_at desc);

create or replace function public.credit_wallet(p_user uuid, p_coins integer, p_points integer)
returns void language sql security definer set search_path = public as $$
  insert into public.user_wallets(user_id, coins, points) values (p_user, p_coins, p_points)
  on conflict (user_id) do update
    set coins = public.user_wallets.coins + excluded.coins,
        points = public.user_wallets.points + excluded.points, updated_at = now();
$$;
revoke all on function public.credit_wallet(uuid,integer,integer) from public, anon, authenticated;

create or replace function public.claim_daily_reward()
returns jsonb language plpgsql security definer set search_path = public as $$
declare today date := (now() at time zone 'Asia/Dhaka')::date;
        last_claim record; new_streak integer; d smallint; rw public.daily_rewards;
begin
  if auth.uid() is null or not public.is_active_user() then raise exception 'Not allowed'; end if;
  select claim_date, streak into last_claim from public.reward_claims
   where user_id = auth.uid() order by claim_date desc limit 1;
  if found and last_claim.claim_date = today then raise exception 'Already claimed today'; end if;
  new_streak := case when found and last_claim.claim_date = today - 1 then last_claim.streak + 1 else 1 end;
  d := ((new_streak - 1) % 7) + 1;
  select * into rw from public.daily_rewards where day_number = d;
  begin
    insert into public.reward_claims(user_id, claim_date, day_number, streak, coins, points, gift)
    values (auth.uid(), today, d, new_streak, rw.coins, rw.points, rw.gift);
  exception when unique_violation then raise exception 'Already claimed today';
  end;
  insert into public.reward_transactions(user_id, kind, coins, points, note)
  values (auth.uid(), 'daily_claim', rw.coins, rw.points, 'Day ' || d);
  perform public.credit_wallet(auth.uid(), rw.coins, rw.points);
  return jsonb_build_object('day', d, 'streak', new_streak, 'coins', rw.coins, 'points', rw.points, 'gift', rw.gift);
end $$;
revoke all on function public.claim_daily_reward() from public, anon;

create or replace function public.admin_adjust_wallet(p_user uuid, p_coins integer, p_points integer, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('manage_rewards') then raise exception 'Not allowed'; end if;
  perform public.credit_wallet(p_user, p_coins, p_points);
  insert into public.reward_transactions(user_id, kind, coins, points, note)
  values (p_user, case when p_coins < 0 or p_points < 0 then 'admin_deduct' else 'admin_grant' end, p_coins, p_points, p_note);
end $$;
revoke all on function public.admin_adjust_wallet(uuid,integer,integer,text) from public, anon;

-- Advertisements
create type public.ad_type as enum ('banner','native','rewarded','interstitial');
create table public.advertisements (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  ad_type public.ad_type not null,
  screen_key text not null,
  admob_unit_id text not null,
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- ads must never appear in these areas
  constraint ad_forbidden_screens check (screen_key not in
    ('private_chat','team_chat','tournament_chat','tournament_registration','room_credentials','active_match')),
  constraint reward_only_rewarded check (ad_type = 'rewarded' or reward_coins = 0)
);
create trigger trg_ads_updated before update on public.advertisements
  for each row execute function public.set_updated_at();

create table public.sponsored_tournaments (
  tournament_id uuid primary key references public.tournaments(id) on delete cascade,
  sponsor_name text not null,
  sponsor_logo_url text,
  link_url text check (link_url is null or link_url ~* '^https?://'),
  priority integer not null default 0,
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.ad_reward_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  advertisement_id uuid not null references public.advertisements(id) on delete restrict,
  external_txn_id text not null unique,          -- AdMob server-side verification transaction id
  coins integer not null check (coins >= 0),
  created_at timestamptz not null default now()
);
create index ad_reward_user_idx on public.ad_reward_transactions(user_id, created_at desc);

-- Called only by the backend (Edge Function) after AdMob SSV verification
create or replace function public.grant_ad_reward(p_user uuid, p_ad uuid, p_txn text)
returns boolean language plpgsql security definer set search_path = public as $$
declare ad public.advertisements; today_count integer; inserted uuid;
begin
  select * into ad from public.advertisements where id = p_ad and is_active and ad_type = 'rewarded';
  if not found then raise exception 'Invalid rewarded ad'; end if;
  select count(*) into today_count from public.ad_reward_transactions
   where user_id = p_user and (created_at at time zone 'Asia/Dhaka')::date = (now() at time zone 'Asia/Dhaka')::date;
  if today_count >= 10 then raise exception 'Daily rewarded ad limit reached'; end if;
  insert into public.ad_reward_transactions(user_id, advertisement_id, external_txn_id, coins)
  values (p_user, p_ad, p_txn, ad.reward_coins) on conflict (external_txn_id) do nothing returning id into inserted;
  if inserted is null then return false; end if;      -- replayed verification, no double credit
  insert into public.reward_transactions(user_id, kind, coins, ref_id, note)
  values (p_user, 'ad_reward', ad.reward_coins, inserted, 'Rewarded ad');
  perform public.credit_wallet(p_user, ad.reward_coins, 0);
  return true;
end $$;
revoke all on function public.grant_ad_reward(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.grant_ad_reward(uuid,uuid,text) to service_role;

create or replace view public.leaderboard as
  select p.id as user_id, p.username, p.gaming_name, p.avatar_url, w.points,
         rank() over (order by w.points desc) as rank
    from public.user_wallets w join public.profiles p on p.id = w.user_id
   where w.points > 0 order by w.points desc limit 100;
revoke all on public.leaderboard from anon;
grant select on public.leaderboard to authenticated;

create trigger trg_audit_ads after insert or update or delete on public.advertisements
  for each row execute function public.audit_row();
create trigger trg_audit_daily_rewards after insert or update or delete on public.daily_rewards
  for each row execute function public.audit_row();
create trigger trg_audit_sponsored after insert or update or delete on public.sponsored_tournaments
  for each row execute function public.audit_row();

alter table public.user_wallets enable row level security;
alter table public.daily_rewards enable row level security;
alter table public.reward_claims enable row level security;
alter table public.reward_transactions enable row level security;
alter table public.advertisements enable row level security;
alter table public.sponsored_tournaments enable row level security;
alter table public.ad_reward_transactions enable row level security;

create policy wallet_select on public.user_wallets for select to authenticated using (user_id = auth.uid());
create policy dr_select on public.daily_rewards for select to authenticated using (true);
create policy dr_admin on public.daily_rewards for all to authenticated
  using (public.has_permission('manage_rewards')) with check (public.has_permission('manage_rewards'));
create policy claims_select on public.reward_claims for select to authenticated using (user_id = auth.uid());
create policy rtx_select on public.reward_transactions for select to authenticated
  using (user_id = auth.uid() or public.has_permission('manage_rewards'));
create policy ads_select on public.advertisements for select to authenticated
  using (is_active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at >= now())
         or public.has_permission('manage_ads'));
create policy ads_admin on public.advertisements for all to authenticated
  using (public.has_permission('manage_ads')) with check (public.has_permission('manage_ads'));
create policy sponsored_select on public.sponsored_tournaments for select to authenticated using (true);
create policy sponsored_admin on public.sponsored_tournaments for all to authenticated
  using (public.has_permission('manage_ads')) with check (public.has_permission('manage_ads'));
create policy adrtx_select on public.ad_reward_transactions for select to authenticated
  using (user_id = auth.uid() or public.has_permission('manage_rewards'));
-- no client INSERT/UPDATE/DELETE on wallets, claims, transactions or ad rewards
revoke insert, update, delete on public.user_wallets, public.reward_claims,
  public.reward_transactions, public.ad_reward_transactions from authenticated, anon;

-- ============================================================
-- 20260101000010_moderation.sql
-- ============================================================
-- Reports, moderation actions (suspension), tighter admin policies
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('user','team','tournament','private_message','team_message','tournament_message')),
  target_id uuid not null,
  reported_user_id uuid references public.profiles(id) on delete set null,
  reason text not null check (char_length(reason) between 3 and 500),
  snapshot jsonb,                       -- copy of reported message, taken at report time
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  reviewed_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create index reports_status_idx on public.reports(status, created_at desc);

create table public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references public.profiles(id),
  target_user_id uuid not null references public.profiles(id) on delete cascade,
  action_type text not null check (action_type in ('warn','suspend','unsuspend','delete_content')),
  reason text not null,
  report_id uuid references public.reports(id) on delete set null,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create or replace function public.trg_apply_moderation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.action_type = 'suspend' then
    update public.profiles set is_suspended = true where id = new.target_user_id;
  elsif new.action_type = 'unsuspend' then
    update public.profiles set is_suspended = false where id = new.target_user_id;
  elsif new.action_type = 'warn' then
    perform public.notify(new.target_user_id, 'moderation_warning', 'Account warning', new.reason, '{}'::jsonb, 'warn:' || new.id);
  end if;
  return null;
end $$;
create trigger trg_moderation_apply after insert on public.moderation_actions
  for each row execute function public.trg_apply_moderation();
create trigger trg_audit_moderation after insert or update or delete on public.moderation_actions
  for each row execute function public.audit_row();

-- Reporting messages: verifies the reporter can see the message, stores a snapshot
create or replace function public.report_message(p_kind text, p_message uuid, p_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare snap jsonb; sender uuid; conv uuid; rid uuid; ttype text;
begin
  if p_kind = 'private' then
    select m.conversation_id, m.sender_id, to_jsonb(m) into conv, sender, snap from public.private_messages m where m.id = p_message;
    if conv is null or not public.can_access_private_conversation(conv) then raise exception 'Not allowed'; end if;
    ttype := 'private_message';
  elsif p_kind = 'team' then
    select m.conversation_id, m.sender_id, to_jsonb(m) into conv, sender, snap from public.team_messages m where m.id = p_message;
    if conv is null or not public.can_access_team_conversation(conv) then raise exception 'Not allowed'; end if;
    ttype := 'team_message';
  elsif p_kind = 'tournament' then
    select m.conversation_id, m.sender_id, to_jsonb(m) into conv, sender, snap from public.tournament_messages m where m.id = p_message;
    if conv is null or not public.can_access_tournament_conversation(conv) then raise exception 'Not allowed'; end if;
    ttype := 'tournament_message';
  else raise exception 'Unknown message kind'; end if;
  insert into public.reports(reporter_id, target_type, target_id, reported_user_id, reason, snapshot)
  values (auth.uid(), ttype, p_message, sender, p_reason, snap) returning id into rid;
  return rid;
end $$;
revoke all on function public.report_message(text,uuid,text) from public, anon;

alter table public.reports enable row level security;
alter table public.moderation_actions enable row level security;

create policy reports_insert on public.reports for insert to authenticated
  with check (reporter_id = auth.uid() and status = 'open' and snapshot is null and reviewed_by is null
              and target_type in ('user','team','tournament'));
create policy reports_select on public.reports for select to authenticated
  using (reporter_id = auth.uid() or public.has_permission('manage_reports'));
create policy reports_review on public.reports for update to authenticated
  using (public.has_permission('manage_reports')) with check (public.has_permission('manage_reports'));
create policy modact_select on public.moderation_actions for select to authenticated
  using (public.has_permission('manage_reports') or public.has_permission('manage_users'));
create policy modact_insert on public.moderation_actions for insert to authenticated
  with check (admin_id = auth.uid() and (public.has_permission('manage_users') or public.has_permission('manage_reports')));

-- Replace the broad "any admin" policies with permission-scoped ones
drop policy profiles_admin_update on public.profiles;
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.has_permission('manage_users')) with check (public.has_permission('manage_users'));
drop policy teams_admin on public.teams;
create policy teams_admin on public.teams for all to authenticated
  using (public.has_permission('manage_teams')) with check (public.has_permission('manage_teams'));

-- ============================================================
-- 20260101000011_profile_privacy.sql
-- ============================================================
-- Contact / social links move out of the world-readable profiles table
create table public.profile_contacts (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  discord text, whatsapp text, telegram text, youtube text,
  facebook text, instagram text, tiktok text,
  custom_links jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);
insert into public.profile_contacts(user_id, discord, whatsapp, telegram, youtube, facebook, instagram, tiktok, custom_links)
  select id, discord, whatsapp, telegram, youtube, facebook, instagram, tiktok, custom_links from public.profiles;
alter table public.profiles drop column discord, drop column whatsapp, drop column telegram,
  drop column youtube, drop column facebook, drop column instagram, drop column tiktok, drop column custom_links;
create trigger trg_contacts_updated before update on public.profile_contacts
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, avatar_url)
  values (new.id, new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'avatar_url');
  insert into public.user_settings (user_id) values (new.id);
  insert into public.profile_contacts (user_id) values (new.id);
  insert into public.player_availability (player_id) values (new.id);
  return new;
end $$;

alter table public.profile_contacts enable row level security;
create policy contacts_select on public.profile_contacts for select to authenticated
  using (user_id = auth.uid() or public.same_team(user_id, auth.uid()) or public.has_permission('manage_users'));
create policy contacts_insert on public.profile_contacts for insert to authenticated with check (user_id = auth.uid());
create policy contacts_update on public.profile_contacts for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ============================================================
-- 20260101000012_storage.sql
-- ============================================================
-- Storage buckets and policies
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars','avatars', true, 2097152, array['image/jpeg','image/png','image/webp']),
  ('team-logos','team-logos', true, 2097152, array['image/jpeg','image/png','image/webp']),
  ('tournament-banners','tournament-banners', true, 4194304, array['image/jpeg','image/png','image/webp']),
  ('chat-images','chat-images', false, 4194304, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

-- Path conventions:
--   avatars/<user_id>/<file>            team-logos/<team_id>/<file>
--   tournament-banners/<user_id>/<file> chat-images/<private|team|tournament>/<conversation_id>/<file>
create policy "public media readable" on storage.objects for select to authenticated
  using (bucket_id in ('avatars','team-logos','tournament-banners'));

create policy "avatars own write" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars own update" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "team logos manager write" on storage.objects for insert to authenticated
  with check (bucket_id = 'team-logos' and public.is_team_manager(public.safe_uuid((storage.foldername(name))[1])));
create policy "team logos manager update" on storage.objects for update to authenticated
  using (bucket_id = 'team-logos' and public.is_team_manager(public.safe_uuid((storage.foldername(name))[1])));
create policy "team logos manager delete" on storage.objects for delete to authenticated
  using (bucket_id = 'team-logos' and public.is_team_manager(public.safe_uuid((storage.foldername(name))[1])));

create policy "banners organizer write" on storage.objects for insert to authenticated
  with check (bucket_id = 'tournament-banners' and (storage.foldername(name))[1] = auth.uid()::text
    and (public.has_permission('official_tournaments')
         or exists (select 1 from public.profiles where id = auth.uid() and account_type = 'manager')));
create policy "banners organizer delete" on storage.objects for delete to authenticated
  using (bucket_id = 'tournament-banners' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "chat images read" on storage.objects for select to authenticated
  using (bucket_id = 'chat-images'
         and public.can_access_chat((storage.foldername(name))[1], public.safe_uuid((storage.foldername(name))[2])));
create policy "chat images write" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-images' and public.is_active_user()
         and public.can_access_chat((storage.foldername(name))[1], public.safe_uuid((storage.foldername(name))[2])));
