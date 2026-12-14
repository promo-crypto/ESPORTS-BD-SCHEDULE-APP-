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
