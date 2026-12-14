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
