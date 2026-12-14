import { createClient } from '@supabase/supabase-js';
import { env } from './env';

/** Browser client with the public anon key only. All authorization is enforced by RLS and SQL functions. */
export const supabase = createClient(env.supabaseUrl, env.supabaseAnonKey, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: false },
});
