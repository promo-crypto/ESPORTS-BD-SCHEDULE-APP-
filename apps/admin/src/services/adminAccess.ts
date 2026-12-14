import type { AdminLevel, AdminPermission } from '@esports-bd/types';
import { supabase } from '../lib/supabase';

export interface AdminAccess { level: AdminLevel; permissions: AdminPermission[] }

/** Reads the caller's own role and permissions (RLS only returns the caller's rows). Null = not an admin. */
export async function fetchAdminAccess(userId: string): Promise<AdminAccess | null> {
  const { data: role, error } = await supabase.from('user_roles').select('admin_level').eq('user_id', userId).maybeSingle();
  if (error) throw error;
  if (!role) return null;
  const { data: perms, error: pErr } = await supabase.from('admin_permissions').select('permission').eq('user_id', userId);
  if (pErr) throw pErr;
  return { level: role.admin_level as AdminLevel, permissions: (perms ?? []).map((p) => p.permission as AdminPermission) };
}
