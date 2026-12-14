export const APP_NAME = 'ESPORTS BD';
export const DISPLAY_TIMEZONE = 'Asia/Dhaka';
export const MAX_MAIN_PLAYERS = 5;
export const MAX_SUBSTITUTES = 1;
export const DAILY_REWARD_CYCLE_DAYS = 7;
/** Screens where ads must never be shown (also enforced by a DB constraint). */
export const AD_FORBIDDEN_SCREENS = ['private_chat', 'team_chat', 'tournament_chat', 'tournament_registration', 'room_credentials', 'active_match'] as const;
export const STORAGE_BUCKETS = { avatars: 'avatars', teamLogos: 'team-logos', tournamentBanners: 'tournament-banners', chatImages: 'chat-images' } as const;
