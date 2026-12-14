import * as Linking from 'expo-linking';
import { useLocalSearchParams } from 'expo-router';
import { useEffect } from 'react';
import { PlaceholderScreen } from '@/components/common/PlaceholderScreen';
import { exchangeFromUrl } from '@/services/auth';

/** Password-recovery link: exchanges the code for a session, then shows the new-password form (Phase 03). */
export default function ResetPassword() {
  const { code } = useLocalSearchParams<{ code?: string }>();
  useEffect(() => { if (code) void exchangeFromUrl(`${Linking.createURL('auth/reset-password')}?code=${code}`).catch(() => undefined); }, [code]);
  return <PlaceholderScreen title="Set a new password" />;
}
