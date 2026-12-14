import { useAdminAuth } from '../features/auth/AdminAuthProvider';
import { GlassCard } from '../components/ui/GlassCard';

export function DashboardPage() {
  const { access } = useAdminAuth();
  return (
    <>
      <h1>Dashboard</h1>
      <GlassCard className="pad">
        <p>Signed in as <strong>{access?.level === 'super_admin' ? 'Super Admin' : 'Admin'}</strong>.</p>
        <p className="muted">Statistics widgets are built in Phase 03 (UI) and connected to live data in Phase 04.</p>
      </GlassCard>
    </>
  );
}
