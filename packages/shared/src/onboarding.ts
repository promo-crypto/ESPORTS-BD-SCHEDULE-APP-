import type { Profile } from '@esports-bd/types';

export type OnboardingStep = 'profile' | 'account_type' | 'done';

/** Required profile fields (account type is a separate second step). Mirrors the DB's profile_completed rule. */
const REQUIRED_FIELDS = ['full_name', 'username', 'avatar_url', 'country', 'gaming_name', 'free_fire_uid', 'bio'] as const;

export function getOnboardingStep(profile: Profile | null | undefined): OnboardingStep {
  if (!profile) return 'profile';
  if (!REQUIRED_FIELDS.every((f) => !!profile[f])) return 'profile';
  if (!profile.account_type) return 'account_type';
  return 'done';
}
