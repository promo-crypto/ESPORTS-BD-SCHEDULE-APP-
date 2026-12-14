import { useState } from 'react';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { Navigate, useNavigate } from 'react-router-dom';
import { signInSchema, type SignInInput } from '@esports-bd/validation';
import { supabase } from '../lib/supabase';
import { fetchAdminAccess } from '../services/adminAccess';
import { useAdminAuth } from '../features/auth/AdminAuthProvider';
import { GlassCard } from '../components/ui/GlassCard';

/** Admin sign-in. There is no public role selection and no sign-up: only existing admin accounts get in. */
export function LoginPage() {
  const navigate = useNavigate();
  const { session, access } = useAdminAuth();
  const [error, setError] = useState<string | null>(null);
  const { register, handleSubmit, formState: { errors, isSubmitting } } = useForm<SignInInput>({ resolver: zodResolver(signInSchema) });

  if (session && access) return <Navigate to="/" replace />;

  const onSubmit = handleSubmit(async (values) => {
    setError(null);
    const { data, error: authError } = await supabase.auth.signInWithPassword(values);
    if (authError || !data.user) { setError('Invalid email or password.'); return; }
    const adminAccess = await fetchAdminAccess(data.user.id).catch(() => null);
    if (!adminAccess) { await supabase.auth.signOut(); setError('This account does not have admin access.'); return; }
    navigate('/', { replace: true });
  });

  return (
    <div className="center">
      <GlassCard variant="modal" className="login-card">
        <h1>ESPORTS BD Admin</h1>
        <form onSubmit={(e) => void onSubmit(e)} noValidate>
          <label>Email<input type="email" autoComplete="username" {...register('email')} /></label>
          {errors.email && <p className="field-error">{errors.email.message}</p>}
          <label>Password<input type="password" autoComplete="current-password" {...register('password')} /></label>
          {errors.password && <p className="field-error">{errors.password.message}</p>}
          {error && <p className="field-error" role="alert">{error}</p>}
          <button className="btn" type="submit" disabled={isSubmitting}>{isSubmitting ? 'Signing in…' : 'Sign in'}</button>
        </form>
      </GlassCard>
    </div>
  );
}
