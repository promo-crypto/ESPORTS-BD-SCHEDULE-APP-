import { DISPLAY_TIMEZONE } from './constants';

/** Timestamps are stored in UTC; always render them in Asia/Dhaka. */
export function formatDhaka(iso: string | Date, opts: Intl.DateTimeFormatOptions = { dateStyle: 'medium', timeStyle: 'short' }): string {
  const d = typeof iso === 'string' ? new Date(iso) : iso;
  return new Intl.DateTimeFormat('en-BD', { timeZone: DISPLAY_TIMEZONE, ...opts }).format(d);
}
export function isPast(iso: string): boolean {
  return new Date(iso).getTime() <= Date.now();
}
