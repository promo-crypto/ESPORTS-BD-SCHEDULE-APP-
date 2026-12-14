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
