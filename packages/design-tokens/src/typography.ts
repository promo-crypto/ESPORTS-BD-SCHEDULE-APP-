/** Helvetica Neue is preferred where it exists (iOS/macOS); Inter is bundled everywhere else. */
export const fontWeights = { regular: '400', medium: '500', semibold: '600' } as const;

/** Names registered by @expo-google-fonts/inter in the mobile app. */
export const interFonts = {
  regular: 'Inter_400Regular',
  medium: 'Inter_500Medium',
  semibold: 'Inter_600SemiBold',
} as const;

export const helveticaNeue = 'Helvetica Neue';

/** CSS stack for the admin web app. */
export const webFontStack =
  '"Helvetica Neue", Helvetica, Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif';

export type TextVariant = 'display' | 'title' | 'heading' | 'body' | 'bodyStrong' | 'caption' | 'label';

export const textVariants: Record<TextVariant, { fontSize: number; lineHeight: number; weight: keyof typeof fontWeights }> = {
  display: { fontSize: 32, lineHeight: 40, weight: 'semibold' },
  title: { fontSize: 24, lineHeight: 32, weight: 'semibold' },
  heading: { fontSize: 18, lineHeight: 26, weight: 'semibold' },
  body: { fontSize: 15, lineHeight: 22, weight: 'regular' },
  bodyStrong: { fontSize: 15, lineHeight: 22, weight: 'medium' },
  caption: { fontSize: 13, lineHeight: 18, weight: 'regular' },
  label: { fontSize: 12, lineHeight: 16, weight: 'medium' },
};

