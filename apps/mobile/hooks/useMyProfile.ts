import { useQuery } from '@tanstack/react-query';
import { fetchMyProfile } from '@/services/profiles';
import { queryKeys } from '@/services/queryClient';

export function useMyProfile(userId: string | undefined) {
  return useQuery({ queryKey: queryKeys.profile(userId ?? 'anon'), queryFn: () => fetchMyProfile(userId!), enabled: !!userId });
}
