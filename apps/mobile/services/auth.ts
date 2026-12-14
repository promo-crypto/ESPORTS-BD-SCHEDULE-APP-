import * as Linking from 'expo-linking';
import * as WebBrowser from 'expo-web-browser';
import { supabase } from './supabase';

WebBrowser.maybeCompleteAuthSession();

const redirect = (path: string) => Linking.createURL(path);

export async function signUpWithEmail(email: string, password: string, fullName: string) {
  const { error } = await supabase.auth.signUp({
    email, password, options: { data: { full_name: fullName }, emailRedirectTo: redirect('auth/callback') },
  });
  if (error) throw error;
}
export async function signInWithEmail(email: string, password: string) {
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw error;
}
export async function sendPasswordReset(email: string) {
  const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo: redirect('auth/reset-password') });
  if (error) throw error;
}
export async function updatePassword(password: string) {
  const { error } = await supabase.auth.updateUser({ password });
  if (error) throw error;
}
export async function signOut() {
  const { error } = await supabase.auth.signOut();
  if (error) throw error;
}

/** Real Google OAuth through Supabase (PKCE). Returns false if the user closed the browser. */
export async function signInWithGoogle(): Promise<boolean> {
  const redirectTo = redirect('auth/callback');
  const { data, error } = await supabase.auth.signInWithOAuth({ provider: 'google', options: { redirectTo, skipBrowserRedirect: true } });
  if (error || !data.url) throw error ?? new Error('Could not start Google sign-in');
  const result = await WebBrowser.openAuthSessionAsync(data.url, redirectTo);
  if (result.type !== 'success') return false;
  return exchangeFromUrl(result.url);
}

/** Completes email-verification / OAuth / recovery links that open the app. */
export async function exchangeFromUrl(url: string): Promise<boolean> {
  const code = new URL(url).searchParams.get('code');
  if (!code) return false;
  const { error } = await supabase.auth.exchangeCodeForSession(code);
  if (error) throw error;
  return true;
}
