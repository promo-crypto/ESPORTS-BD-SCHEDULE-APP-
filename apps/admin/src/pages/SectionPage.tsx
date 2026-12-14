import { useLocation } from 'react-router-dom';
import { NAV_ITEMS } from '../features/navigation/navigation';
import { useAdminAuth } from '../features/auth/AdminAuthProvider';
import { GlassCard } from '../components/ui/GlassCard';

/** Route target for admin sections. Each section's screen is implemented in Phase 03; access is checked per permission here too. */
export function SectionPage() {
  const { pathname } = useLocation();
  const { can } = useAdminAuth();
  const item = NAV_ITEMS.find((i) => i.path === pathname);
  if (!item) return <h1>Not found</h1>;
  if (item.permission && !can(item.permission)) return <GlassCard className="pad"><p>You do not have permission to view this section.</p></GlassCard>;
  return (<><h1>{item.label}</h1><GlassCard className="pad"><p className="muted">Screen arrives in Phase 03.</p></GlassCard></>);
}
