/** Brand palette — exact values from the Ocean Blue & Teal Gradient reference. Do not change. */
export const palette = {
  navy: '#071A3D',
  blue: '#174EA6',
  teal: '#16A6B6',
  mint: '#73D9C2',
  light: '#E5FFF5',
} as const;

/** Neutrals derived from the navy hue (cool, slightly blue-tinted). */
export const neutrals = {
  n950: '#050F26',
  n900: '#0B1F44',
  n800: '#1A2F55',
  n700: '#2D4268',
  n600: '#46597C',
  n500: '#657895',
  n400: '#8D9DB5',
  n300: '#B4C0D2',
  n200: '#D5DDE8',
  n100: '#EAEFF5',
  n50: '#F5F8FB',
  white: '#FFFFFF',
} as const;

export const status = {
  success: '#2FBF8F',
  warning: '#F2B84B',
  danger: '#E5484D',
  info: palette.teal,
} as const;

export const gradients = {
  /** Main app background (top → bottom). */
  ocean: [palette.navy, '#0E3170', palette.blue] as const,
  /** Accent / call-to-action gradient. */
  aurora: [palette.blue, palette.teal, palette.mint] as const,
  /** Official tournament highlight. */
  official: [palette.teal, palette.mint] as const,
} as const;

export type ThemeMode = 'dark' | 'light';

export interface SemanticColors {
  background: string;
  backgroundGradient: readonly [string, string, string];
  textPrimary: string;
  textSecondary: string;
  textOnAccent: string;
  accent: string;
  accentSoft: string;
  border: string;
  divider: string;
  success: string;
  warning: string;
  danger: string;
  info: string;
}

export const semanticColors: Record<ThemeMode, SemanticColors> = {
  dark: {
    background: palette.navy,
    backgroundGradient: gradients.ocean,
    textPrimary: palette.light,
    textSecondary: 'rgba(229, 255, 245, 0.72)',
    textOnAccent: palette.navy,
    accent: palette.mint,
    accentSoft: 'rgba(115, 217, 194, 0.18)',
    border: 'rgba(229, 255, 245, 0.18)',
    divider: 'rgba(229, 255, 245, 0.10)',
    ...status,
  },
  light: {
    background: palette.light,
    backgroundGradient: [palette.light, '#CDEFEA', '#BFE3EE'],
    textPrimary: palette.navy,
    textSecondary: neutrals.n600,
    textOnAccent: palette.light,
    accent: palette.blue,
    accentSoft: 'rgba(23, 78, 166, 0.12)',
    border: 'rgba(7, 26, 61, 0.14)',
    divider: 'rgba(7, 26, 61, 0.08)',
    ...status,
  },
};
