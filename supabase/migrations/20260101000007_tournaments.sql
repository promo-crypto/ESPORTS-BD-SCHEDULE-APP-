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
