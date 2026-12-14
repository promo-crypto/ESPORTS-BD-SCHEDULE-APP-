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
