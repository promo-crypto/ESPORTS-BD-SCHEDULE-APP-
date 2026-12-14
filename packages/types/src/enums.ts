/** Enum values mirror the Postgres enums in supabase/migrations. Keep both in sync. */
export const ACCOUNT_TYPES = ['player', 'manager'] as const;
export const ADMIN_LEVELS = ['admin', 'super_admin'] as const;
export const ADMIN_PERMISSIONS = [
  'manage_users', 'manage_teams', 'manage_tournaments', 'official_tournaments', 'manage_ads',
  'manage_rewards', 'manage_reports', 'send_notifications', 'view_audit_logs',
] as const;
export const INVITATION_STATUSES = ['pending', 'accepted', 'declined', 'cancelled', 'expired'] as const;
export const AVAILABILITY_STATUSES = ['available', 'unavailable', 'offline'] as const;
export const UNAVAILABLE_REASONS = ['sick', 'internet_problem', 'device_problem', 'personal_reason', 'other'] as const;
export const MATCH_CATEGORIES = ['battle_royale', 'clash_squad', 'casual', 'sniper', 'custom', 'championship'] as const;
export const TOURNAMENT_FORMATS = ['qualifier', 'quarter_final', 'semi_final', 'grand_final', 'league', 'knockout', 'championship'] as const;
export const TOURNAMENT_STATUSES = ['draft', 'published', 'registration_closed', 'ongoing', 'completed', 'cancelled'] as const;
export const REGISTRATION_STATUSES = ['pending', 'payment_pending', 'confirmed', 'rejected', 'cancelled'] as const;
export const ROOM_METHODS = ['room_credentials', 'external_links'] as const;
export const AD_TYPES = ['banner', 'native', 'rewarded', 'interstitial'] as const;
export const CHAT_KINDS = ['private', 'team', 'tournament'] as const;

export type AccountType = (typeof ACCOUNT_TYPES)[number];
export type AdminLevel = (typeof ADMIN_LEVELS)[number];
export type AdminPermission = (typeof ADMIN_PERMISSIONS)[number];
export type InvitationStatus = (typeof INVITATION_STATUSES)[number];
export type AvailabilityStatus = (typeof AVAILABILITY_STATUSES)[number];
export type UnavailableReason = (typeof UNAVAILABLE_REASONS)[number];
export type MatchCategory = (typeof MATCH_CATEGORIES)[number];
export type TournamentFormat = (typeof TOURNAMENT_FORMATS)[number];
export type TournamentStatus = (typeof TOURNAMENT_STATUSES)[number];
export type RegistrationStatus = (typeof REGISTRATION_STATUSES)[number];
export type RoomMethod = (typeof ROOM_METHODS)[number];
export type AdType = (typeof AD_TYPES)[number];
export type ChatKind = (typeof CHAT_KINDS)[number];
