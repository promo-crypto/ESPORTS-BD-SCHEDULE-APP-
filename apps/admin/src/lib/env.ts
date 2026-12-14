function required(name: 'VITE_SUPABASE_URL' | 'VITE_SUPABASE_ANON_KEY'): string {
  const v = import.meta.env[name] as string | undefined;
  if (!v) throw new Error(`Missing ${name}. Copy .env.example to apps/admin/.env and fill in your Supabase values.`);
  return v;
}
export const env = { supabaseUrl: required('VITE_SUPABASE_URL'), supabaseAnonKey: required('VITE_SUPABASE_ANON_KEY') };
