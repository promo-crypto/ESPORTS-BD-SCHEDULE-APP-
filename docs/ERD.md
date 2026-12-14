# ERD — ESPORTS BD

Generated from the real foreign keys of the applied schema (`auth.users` is Supabase Auth).

```mermaid
erDiagram
  auth.users ||--o{ profiles : has
  profiles ||--o{ user_roles : has
  profiles ||--o{ user_settings : has
  profiles ||--o{ teams : has
  profiles ||--o{ team_members : has
  teams ||--o{ team_members : has
  profiles ||--o{ team_invitations : has
  teams ||--o{ team_invitations : has
  teams ||--o{ team_social_links : has
  profiles ||--o{ admin_permissions : has
  profiles ||--o{ player_availability : has
  profiles ||--o{ player_schedules : has
  profiles ||--o{ availability_history : has
  profiles ||--o{ notifications : has
  profiles ||--o{ notification_preferences : has
  profiles ||--o{ push_tokens : has
  profiles ||--o{ tournaments : has
  tournaments ||--o{ tournament_stages : has
  tournaments ||--o{ tournament_schedules : has
  tournament_stages ||--o{ tournament_schedules : has
  profiles ||--o{ tournament_registrations : has
  teams ||--o{ tournament_registrations : has
  tournaments ||--o{ tournament_registrations : has
  profiles ||--o{ tournament_lineups : has
  tournament_registrations ||--o{ tournament_lineups : has
  profiles ||--o{ tournament_participants : has
  teams ||--o{ tournament_participants : has
  tournaments ||--o{ tournament_participants : has
  tournament_registrations ||--o{ tournament_participants : has
  tournaments ||--o{ tournament_room_credentials : has
  teams ||--o{ tournament_results : has
  tournaments ||--o{ tournament_results : has
  profiles ||--o{ user_schedule_entries : has
  tournaments ||--o{ user_schedule_entries : has
  tournament_schedules ||--o{ user_schedule_entries : has
  tournaments ||--o{ schedule_change_history : has
  tournament_schedules ||--o{ schedule_change_history : has
  profiles ||--o{ private_conversations : has
  teams ||--o{ private_conversations : has
  profiles ||--o{ private_messages : has
  private_conversations ||--o{ private_messages : has
  teams ||--o{ team_conversations : has
  profiles ||--o{ team_messages : has
  team_conversations ||--o{ team_messages : has
  tournaments ||--o{ tournament_conversations : has
  profiles ||--o{ tournament_messages : has
  tournament_conversations ||--o{ tournament_messages : has
  profiles ||--o{ chat_read_state : has
  profiles ||--o{ user_wallets : has
  profiles ||--o{ reward_claims : has
  profiles ||--o{ reward_transactions : has
  profiles ||--o{ sponsored_tournaments : has
  tournaments ||--o{ sponsored_tournaments : has
  profiles ||--o{ ad_reward_transactions : has
  advertisements ||--o{ ad_reward_transactions : has
  profiles ||--o{ reports : has
  profiles ||--o{ moderation_actions : has
  reports ||--o{ moderation_actions : has
  profiles ||--o{ profile_contacts : has
```
