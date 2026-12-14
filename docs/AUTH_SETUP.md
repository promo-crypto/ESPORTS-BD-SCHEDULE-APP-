# Auth setup

1. **Supabase**: Authentication → URL Configuration. Site URL: your admin URL. Redirect URLs: `esportsbd://auth/callback`,
   `esportsbd://auth/reset-password` (and Expo dev URLs printed by `npx expo start`, e.g. `exp://…/--/auth/callback`).
2. **Email**: enable "Confirm email". Configure SMTP for production.
3. **Google OAuth**: Google Cloud Console → APIs & Services → Credentials → OAuth client (Web application).
   Authorized redirect URI: `https://<project-ref>.supabase.co/auth/v1/callback`. Paste Client ID/Secret in
   Supabase → Authentication → Providers → Google. The app uses PKCE via `services/auth.ts#signInWithGoogle`.
4. **First super admin**: sign up normally, then run in the SQL editor:
   `insert into user_roles(user_id, admin_level) values ('<auth user id>', 'super_admin');`
   Further admins/permissions are granted by a super admin (never self-granted).
