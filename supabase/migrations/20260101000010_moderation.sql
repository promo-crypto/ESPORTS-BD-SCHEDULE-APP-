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
