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
