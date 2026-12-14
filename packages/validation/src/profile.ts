import { z } from 'zod';
import { ACCOUNT_TYPES } from '@esports-bd/types';

const optionalUrl = z.url({ protocol: /^https?$/ }).or(z.literal('')).optional();

/** Matches the DB checks: username ^[a-zA-Z0-9_]{3,20}$, UID 6-15 digits, bio <= 200. */
export const profileSchema = z.object({
  full_name: z.string().trim().min(2, 'Enter your full name').max(60),
  username: z.string().regex(/^[a-zA-Z0-9_]{3,20}$/, '3-20 letters, numbers or underscores'),
  avatar_url: z.string().min(1, 'Profile picture is required'),
  country: z.string().trim().min(2, 'Select your country'),
  gaming_name: z.string().trim().min(2, 'Enter your gaming name').max(30),
  free_fire_uid: z.string().regex(/^[0-9]{6,15}$/, 'Free Fire UID must be 6-15 digits'),
  bio: z.string().trim().min(1, 'Write a short bio').max(200, 'Max 200 characters'),
});

export const profileContactsSchema = z.object({
  discord: z.string().max(60).optional(),
  whatsapp: z.string().max(30).optional(),
  telegram: z.string().max(60).optional(),
  youtube: optionalUrl, facebook: optionalUrl, instagram: optionalUrl, tiktok: optionalUrl,
  custom_links: z.array(z.object({ label: z.string().trim().min(1).max(30), url: z.url({ protocol: /^https?$/ }) })).max(5).default([]),
});

export const accountTypeSchema = z.object({ account_type: z.enum(ACCOUNT_TYPES) });

export type ProfileInput = z.infer<typeof profileSchema>;
export type ProfileContactsInput = z.infer<typeof profileContactsSchema>;
