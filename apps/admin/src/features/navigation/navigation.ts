import type { AdminPermission } from '@esports-bd/types';

export interface NavItem { path: string; label: string; permission?: AdminPermission }

/** Sidebar entries. Items are shown only when the admin holds the permission (the backend enforces it regardless). */
export const NAV_ITEMS: NavItem[] = [
  { path: '/', label: 'Dashboard' },
  { path: '/users', label: 'Users & Roles', permission: 'manage_users' },
  { path: '/teams', label: 'Teams', permission: 'manage_teams' },
  { path: '/tournaments', label: 'Tournaments', permission: 'manage_tournaments' },
  { path: '/official-tournaments', label: 'Official Free Tournaments', permission: 'official_tournaments' },
  { path: '/registrations', label: 'Registrations', permission: 'manage_tournaments' },
  { path: '/ads', label: 'Advertisements', permission: 'manage_ads' },
  { path: '/rewards', label: 'Rewards', permission: 'manage_rewards' },
  { path: '/notifications', label: 'Notifications', permission: 'send_notifications' },
  { path: '/reports', label: 'Reports & Moderation', permission: 'manage_reports' },
  { path: '/audit-logs', label: 'Audit Logs', permission: 'view_audit_logs' },
];
