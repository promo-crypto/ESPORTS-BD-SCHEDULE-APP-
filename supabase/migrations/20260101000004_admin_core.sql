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
