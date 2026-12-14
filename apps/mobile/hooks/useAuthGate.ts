import { getOnboardingStep } from '@esports-bd/shared';
import { useRouter, useSegments } from 'expo-router';
import { useEffect } from 'react';
import { useMyProfile } from './useMyProfile';
import { useSession } from './useSession';

/**
 * Client-side routing guard (UX only — the database enforces real access with RLS).
 * No session → login; profile incomplete → onboarding; otherwise the player or manager area.
 */
export function useAuthGate(): { ready: boolean } {
  const { session, loading } = useSession();
  const profile = useMyProfile(session?.user.id);
  const segments = useSegments();
  const router = useRouter();
  const seg = segments as string[];
  const group = seg[0];
  const ready = !loading && (!session || !profile.isLoading);

  useEffect(() => {
    if (!ready) return;
    if (!session) { if (group !== '(auth)') router.replace('/(auth)/login'); return; }
    if (profile.data?.is_suspended) { if (group !== '(auth)') router.replace('/(auth)/login'); return; }
    const step = getOnboardingStep(profile.data);
    if (step === 'profile') { if (seg[1] !== 'profile' || group !== '(onboarding)') router.replace('/(onboarding)/profile'); return; }
    if (step === 'account_type') { if (seg[1] !== 'account-type' || group !== '(onboarding)') router.replace('/(onboarding)/account-type'); return; }
    const home = profile.data?.account_type === 'manager' ? '/(manager)/dashboard' : '/(player)/home';
    if (group === '(auth)' || group === '(onboarding)' || group === undefined) router.replace(home as never);
  }, [ready, session, profile.data, group, segments, router]);

  return { ready };
}
