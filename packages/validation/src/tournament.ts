import { z } from 'zod';
import { MATCH_CATEGORIES, TOURNAMENT_FORMATS } from '@esports-bd/types';

export const tournamentSchema = z
  .object({
    name: z.string().trim().min(3).max(80),
    banner_url: z.string().optional(),
    category: z.enum(MATCH_CATEGORIES),
    format: z.enum(TOURNAMENT_FORMATS),
    match_at: z.iso.datetime({ offset: true }),
    registration_deadline: z.iso.datetime({ offset: true }),
    entry_fee: z.number().min(0).default(0),
    prize_pool: z.number().min(0).default(0),
    prize_info: z.string().max(500).optional(),
    max_slots: z.number().int().min(2).max(1000),
    rules: z.string().max(5000).optional(),
    description: z.string().max(2000).optional(),
    organizer_info: z.string().max(500).optional(),
    is_official: z.boolean().default(false),
  })
  .refine((v) => new Date(v.registration_deadline) <= new Date(v.match_at), {
    path: ['registration_deadline'], message: 'Registration must close before the match starts',
  })
  .refine((v) => !v.is_official || v.entry_fee === 0, { path: ['entry_fee'], message: 'Official tournaments are free' });

/** 1-5 main players (incomplete lineups are allowed); substitute is optional and never forced. */
export const lineupSchema = z
  .object({ main: z.array(z.uuid()).min(1, 'Select at least one main player').max(5, 'Maximum 5 main players'), substitute: z.uuid().nullable().optional() })
  .refine((v) => new Set(v.main).size === v.main.length, { path: ['main'], message: 'Duplicate players' })
  .refine((v) => !v.substitute || !v.main.includes(v.substitute), { path: ['substitute'], message: 'Substitute must differ from main players' });

export const registerTeamSchema = z.object({ tournament_id: z.uuid(), team_id: z.uuid() }).and(lineupSchema);

export const roomCredentialsSchema = z.object({
  room_id: z.string().max(40).optional(),
  room_password: z.string().max(40).optional(),
  room_opens_at: z.iso.datetime({ offset: true }).optional(),
  instructions: z.string().max(1000).optional(),
  whatsapp_link: z.url({ protocol: /^https?$/ }).optional(),
  discord_link: z.url({ protocol: /^https?$/ }).optional(),
  telegram_link: z.url({ protocol: /^https?$/ }).optional(),
});

export const messageSchema = z
  .object({ body: z.string().trim().max(2000).optional(), image_url: z.string().optional() })
  .refine((v) => !!v.body || !!v.image_url, { message: 'Write a message or attach an image' });
export const reportSchema = z.object({ reason: z.string().trim().min(3).max(500) });
