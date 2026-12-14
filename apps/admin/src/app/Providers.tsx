import { QueryClientProvider } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { AdminAuthProvider } from '../features/auth/AdminAuthProvider';
import { queryClient } from '../lib/queryClient';

export function Providers({ children }: { children: ReactNode }) {
  return <QueryClientProvider client={queryClient}><AdminAuthProvider>{children}</AdminAuthProvider></QueryClientProvider>;
}
