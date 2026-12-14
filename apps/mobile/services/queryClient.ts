import { QueryClient } from '@tanstack/react-query';

export const queryClient = new QueryClient({ defaultOptions: { queries: { staleTime: 30_000, retry: 1 } } });

/** Central query keys so features invalidate consistently. */
export const queryKeys = {
  profile: (id: string) => ['profile', id] as const,
  myTeam: (id: string) => ['team', 'mine', id] as const,
  tournaments: (filters?: unknown) => ['tournaments', filters ?? {}] as const,
  tournament: (id: string) => ['tournament', id] as const,
  mySchedule: (id: string) => ['schedule', id] as const,
  notifications: (id: string) => ['notifications', id] as const,
} as const;
