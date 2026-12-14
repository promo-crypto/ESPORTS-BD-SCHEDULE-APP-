# ESPORTS BD

Esports tournament & team management platform (Garena Free Fire, Bangladesh). Monorepo:

| Path | Purpose |
|---|---|
| `apps/mobile` | Expo SDK 58 / React Native / Expo Router app (Android, web/PWA) |
| `apps/admin` | React + Vite admin dashboard (separate login, permission-gated) |
| `packages/design-tokens` | Colors, typography, spacing, radius, shadows, glass variants, breakpoints |
| `packages/types` | Enums and row types mirroring the database |
| `packages/validation` | Zod schemas shared by both apps (and matching DB checks) |
| `packages/shared` | Constants, Asia/Dhaka date helpers, onboarding rules, RPC contracts, error mapping |
| `supabase` | SQL migrations, combined schema, tests, config |
| `docs` | Architecture, database, security, auth setup |

## Requirements
Node >= 20.19, npm >= 10. Android Studio or a device with Expo Go/dev build for mobile.

## Setup
```bash
npm install
cp apps/mobile/.env.example apps/mobile/.env     # fill EXPO_PUBLIC_SUPABASE_URL / ANON_KEY
cp apps/admin/.env.example apps/admin/.env       # fill VITE_SUPABASE_URL / ANON_KEY
npm run mobile            # Expo dev server
npm run admin             # admin on http://localhost:5174
npm run typecheck         # all workspaces
```

## Database
Apply `supabase/migrations/*.sql` with the Supabase CLI (`supabase link` then `supabase db push`) **or** run
`supabase/esports_bd_full_schema.sql` once on a new project — never both. See `docs/DATABASE.md`.

## Status
Phase 01 (database) and Phase 02 (structure) complete. Screens (Phase 03) and live data (Phase 04) are not built yet;
route files render a placeholder until then. AdMob and push notifications are added when their phases start
(they need a development build and Google/Expo credentials).
