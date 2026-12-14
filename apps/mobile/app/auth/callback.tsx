import { useLocalSearchParams, useRouter } from 'expo-router';
import { useEffect } from 'react';
import { exchangeFromUrl } from '@/services/auth';
import * as Linking from 'expo-linking';

/** Landing route for email-verification links. The auth gate then routes the user onward. */
export default function AuthCallback() {
  const router = useRouter();
  const { code } = useLocalSearchParams<{ code?: string }>();
  useEffect(() => {
    void (async () => {
      try { if (code) await exchangeFromUrl(`${Linking.createURL('auth/callback')}?code=${code}`); } finally { router.replace('/'); }
    })();
  }, [code, router]);
  return null;
}
