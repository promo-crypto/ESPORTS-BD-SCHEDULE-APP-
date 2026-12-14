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
