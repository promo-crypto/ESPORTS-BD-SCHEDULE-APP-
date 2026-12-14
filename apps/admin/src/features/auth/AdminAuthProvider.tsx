import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '../../lib/supabase';
import { fetchAdminAccess, type AdminAccess } from '../../services/adminAccess';

interface AdminAuthState {
  loading: boolean;
  session: Session | null;
  access: AdminAccess | null;
  can: (permission: string) => boolean;
  signOut: () => Promise<void>;
}
const Ctx = createContext<AdminAuthState | null>(null);

export function AdminAuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [access, setAccess] = useState<AdminAccess | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((_evt, s) => {
      setSession(s);
      if (!s) { setAccess(null); setLoading(false); return; }
      // defer: do not call supabase inside the auth callback
      setTimeout(() => {
        fetchAdminAccess(s.user.id)
          .then(setAccess)
          .catch(() => setAccess(null))
          .finally(() => setLoading(false));
      }, 0);
    });
    return () => data.subscription.unsubscribe();
  }, []);

  const value = useMemo<AdminAuthState>(() => ({
    loading, session, access,
    can: (p) => !!access && (access.level === 'super_admin' || access.permissions.includes(p as never)),
    signOut: async () => { await supabase.auth.signOut(); },
  }), [loading, session, access]);

  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useAdminAuth(): AdminAuthState {
  const v = useContext(Ctx);
  if (!v) throw new Error('useAdminAuth must be used inside AdminAuthProvider');
  return v;
}
