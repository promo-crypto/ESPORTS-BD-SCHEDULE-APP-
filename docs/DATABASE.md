# Database

Source of truth: `supabase/migrations/` (12 files, applied in order). `supabase/esports_bd_full_schema.sql` is the same content in one file.
42 tables, all with RLS; see `docs/ERD.md`. Local verification: `npm run db:test` (needs a local Postgres; uses a stubbed `auth`/`storage` schema, so it
is a pre-check, not a replacement for testing on a real Supabase project).

Key server-side functions: `accept_team_invitation`, `register_team_for_tournament`, `update_lineup`, `cancel_registration`, `reject_registration`,
`get_or_create_private_conversation`, `mark_chat_read`, `unread_count`, `report_message`, `claim_daily_reward`, `admin_adjust_wallet`.
Backend-only (service role): `confirm_registration`, `grant_ad_reward`.
