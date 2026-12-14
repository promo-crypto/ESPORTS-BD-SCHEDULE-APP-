import { z } from 'zod';

const httpUrl = z.url({ protocol: /^https?$/ });

export const teamSchema = z.object({
  name: z.string().trim().min(3, 'At least 3 characters').max(40),
  description: z.string().trim().max(300).optional(),
  region: z.string().trim().max(60).optional(),
  logo_url: z.string().optional(),
  discord_server_link: httpUrl.or(z.literal('')).optional(),
  whatsapp_group_link: httpUrl.or(z.literal('')).optional(),
});

export const invitePlayerSchema = z.object({ invited_player_id: z.uuid() });

export const availabilitySchema = z
  .object({
    status: z.enum(['available', 'unavailable', 'offline']),
    reason: z.enum(['sick', 'internet_problem', 'device_problem', 'personal_reason', 'other']).nullable().optional(),
    reason_note: z.string().max(200).nullable().optional(),
    unavailable_until: z.iso.datetime({ offset: true }).nullable().optional(),
  })
  .refine((v) => v.status === 'unavailable' || !v.reason, { path: ['reason'], message: 'A reason is only allowed when unavailable' });

const time = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/, 'Use HH:MM');
export const weeklyScheduleSlotSchema = z
  .object({ day_of_week: z.number().int().min(0).max(6), start_time: time, end_time: time, note: z.string().max(100).optional() })
  .refine((v) => v.end_time > v.start_time, { path: ['end_time'], message: 'End time must be after start time' });
