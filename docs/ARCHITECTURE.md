# Architecture

## Layers
```
UI (app/, components/)  →  hooks (TanStack Query)  →  services (Supabase calls)  →  Postgres (RLS + SQL functions)
                    shared: types · validation (zod) · design-tokens · shared
```
- **UI** renders and reads state only. **Hooks** own server state (TanStack Query). **Services** are the only code that talks to Supabase.
- Business rules live in the database (RLS, constraints, SQL functions such as `register_team_for_tournament`). Client validation (zod) is UX only.
- The client holds the anon key only. Service-role credentials exist only in Edge Function secrets.

## Routing (Expo Router)
Groups `(auth)`, `(onboarding)`, `(player)`, `(manager)` plus `tournament/`, `team/`, `chat/`, `notifications/`, `profile/`, `settings/`.
Player and manager tabs use distinct file names (`home`/`dashboard`, …) because route groups share one URL space.
`hooks/useAuthGate` redirects: no session → login; incomplete profile → `profile`; no account type → `account-type`; else role home.

## Theme
`packages/design-tokens` is the single source for colors (exact brand palette), typography, spacing, radius, shadows and glass variants.
Mobile reads it through `theme/ThemeProvider`; admin injects it as CSS variables. `GlassSurface` uses `expo-blur`, and falls back to
translucent solid fills when `reduceBlur` is on (Android with ≤ 3 GB RAM by default, user-overridable).
Fonts: Helvetica Neue on iOS; bundled Inter 400/500/600 elsewhere.

## Time
Stored in UTC (`timestamptz`); displayed with `formatDhaka()` (Asia/Dhaka).

## Admin
Separate Vite app. Login uses email/password only, then checks `user_roles`; nav items are filtered by `admin_permissions`.
The UI check is cosmetic — every admin action is authorized by RLS / SQL functions.
