import { NavLink, Navigate, Outlet } from 'react-router-dom';
import { useAdminAuth } from '../../features/auth/AdminAuthProvider';
import { NAV_ITEMS } from '../../features/navigation/navigation';
import { GlassCard } from '../ui/GlassCard';

export function AdminLayout() {
  const { loading, session, access, can, signOut } = useAdminAuth();
  if (loading) return <div className="center">Loading…</div>;
  if (!session || !access) return <Navigate to="/login" replace />;
  return (
    <div className="shell">
      <GlassCard variant="nav" className="sidebar">
        <div className="brand">ESPORTS BD <span>Admin</span></div>
        <nav>
          {NAV_ITEMS.filter((i) => !i.permission || can(i.permission)).map((i) => (
            <NavLink key={i.path} to={i.path} end={i.path === '/'} className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}>
              {i.label}
            </NavLink>
          ))}
        </nav>
        <button className="btn btn--ghost" onClick={() => void signOut()}>Sign out</button>
      </GlassCard>
      <main className="content"><Outlet /></main>
    </div>
  );
}
