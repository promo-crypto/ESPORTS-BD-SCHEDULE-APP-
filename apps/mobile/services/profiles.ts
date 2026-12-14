import type { Profile } from '@esports-bd/types';
import { supabase } from './supabase';

export async function fetchMyProfile(userId: string): Promise<Profile | null> {
  const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle();
  if (error) throw error;
  return data as Profile | null;
}
export async function updateMyProfile(userId: string, patch: Partial<Omit<Profile, 'id' | 'profile_completed' | 'is_suspended'>>): Promise<Profile> {
  const { data, error } = await supabase.from('profiles').update(patch).eq('id', userId).select('*').single();
  if (error) throw error;
  return data as Profile;
}
