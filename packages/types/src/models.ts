import type {
  AccountType, AdType, AvailabilityStatus, InvitationStatus, MatchCategory, RegistrationStatus,
  RoomMethod, TournamentFormat, TournamentStatus, UnavailableReason, AdminLevel,
} from './enums';

/** Row shapes of the public tables. Replace with generated types (`supabase gen types`) once linked to a project. */
export interface Profile {
  id: string;
  full_name: string | null;
  username: string | null;
  avatar_url: string | null;
  country: string | null;
  gaming_name: string | null;
  free_fire_uid: string | null;
  bio: string | null;
  account_type: AccountType | null;
  profile_completed: boolean;
  is_suspended: boolean;
  created_at: string;
  updated_at: string;
}

export interface ProfileContacts {
  user_id: string;
  discord: string | null; whatsapp: string | null; telegram: string | null; youtube: string | null;
  facebook: string | null; instagram: string | null; tiktok: string | null;
  custom_links: { label: string; url: string }[];
}

export interface UserRole { user_id: string; admin_level: AdminLevel }

export interface Team {
  id: string; manager_id: string; name: string; logo_url: string | null; description: string | null;
  region: string | null; discord_server_link: string | null; whatsapp_group_link: string | null;
  created_at: string; updated_at: string;
}
export interface TeamMember {
  id: string; team_id: string; player_id: string; role: 'main_player' | 'substitute'; slot: number | null; joined_at: string;
}
export interface TeamInvitation {
  id: string; team_id: string; invited_player_id: string | null; invite_code: string | null;
  status: InvitationStatus; invited_by: string; expires_at: string; created_at: string;
}
export interface PlayerAvailability {
  player_id: string; status: AvailabilityStatus; reason: UnavailableReason | null;
  reason_note: string | null; unavailable_until: string | null; updated_at: string;
}

export interface Tournament {
  id: string; organizer_id: string; is_official: boolean; banner_url: string | null; name: string; game: string;
  category: MatchCategory; format: TournamentFormat; match_at: string; registration_deadline: string;
  entry_fee: number; prize_pool: number; prize_info: string | null; max_slots: number;
  rules: string | null; description: string | null; organizer_info: string | null;
  status: TournamentStatus; room_method: RoomMethod | null; winner_announcement: string | null;
  created_at: string; updated_at: string;
}
export interface TournamentRegistration {
  id: string; tournament_id: string; team_id: string; registered_by: string; status: RegistrationStatus; created_at: string;
}
export interface UserScheduleEntry {
  id: string; user_id: string; tournament_id: string; schedule_id: string;
  participant_role: 'manager' | 'main' | 'substitute'; starts_at: string;
}
export interface Notification {
  id: string; user_id: string; type: string; title: string; body: string | null;
  data: Record<string, unknown>; read_at: string | null; created_at: string;
}
export interface Advertisement {
  id: string; name: string; ad_type: AdType; screen_key: string; admob_unit_id: string;
  reward_coins: number; is_active: boolean;
}
