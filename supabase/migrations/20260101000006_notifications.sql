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
