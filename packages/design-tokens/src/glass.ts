import type { ThemeMode } from './colors';
import type { ShadowKey } from './shadows';

export type GlassVariant = 'card' | 'panel' | 'nav' | 'button' | 'input' | 'modal';

export interface GlassStyle {
  /** Translucent fill used on top of the blur. */
  fill: string;
  /** Fill used when real-time blur is disabled (low-end Android). More opaque so text stays readable. */
  fallbackFill: string;
  border: string;
  /** Blur strength (expo-blur intensity 0-100 / CSS backdrop-filter px = intensity / 3). */
  blur: number;
  /** Subtle top highlight that simulates a reflection. */
  highlight: string;
  shadow: ShadowKey;
}

export const glass: Record<ThemeMode, Record<GlassVariant, GlassStyle>> = {
  dark: {
    card:   { fill: 'rgba(229,255,245,0.08)', fallbackFill: 'rgba(14,49,112,0.92)', border: 'rgba(229,255,245,0.18)', blur: 40, highlight: 'rgba(229,255,245,0.20)', shadow: 'md' },
    panel:  { fill: 'rgba(229,255,245,0.05)', fallbackFill: 'rgba(11,31,68,0.94)',  border: 'rgba(229,255,245,0.12)', blur: 30, highlight: 'rgba(229,255,245,0.12)', shadow: 'sm' },
    nav:    { fill: 'rgba(7,26,61,0.55)',     fallbackFill: 'rgba(7,26,61,0.96)',   border: 'rgba(229,255,245,0.14)', blur: 50, highlight: 'rgba(229,255,245,0.14)', shadow: 'md' },
    button: { fill: 'rgba(115,217,194,0.22)', fallbackFill: 'rgba(22,166,182,0.85)', border: 'rgba(115,217,194,0.45)', blur: 24, highlight: 'rgba(229,255,245,0.30)', shadow: 'sm' },
    input:  { fill: 'rgba(229,255,245,0.07)', fallbackFill: 'rgba(26,47,85,0.95)',  border: 'rgba(229,255,245,0.20)', blur: 20, highlight: 'rgba(229,255,245,0.08)', shadow: 'sm' },
    modal:  { fill: 'rgba(11,31,68,0.72)',    fallbackFill: 'rgba(11,31,68,0.98)',  border: 'rgba(229,255,245,0.22)', blur: 60, highlight: 'rgba(229,255,245,0.22)', shadow: 'lg' },
  },
  light: {
    card:   { fill: 'rgba(255,255,255,0.55)', fallbackFill: 'rgba(255,255,255,0.94)', border: 'rgba(7,26,61,0.12)', blur: 40, highlight: 'rgba(255,255,255,0.85)', shadow: 'md' },
    panel:  { fill: 'rgba(255,255,255,0.40)', fallbackFill: 'rgba(245,248,251,0.96)', border: 'rgba(7,26,61,0.08)', blur: 30, highlight: 'rgba(255,255,255,0.70)', shadow: 'sm' },
    nav:    { fill: 'rgba(229,255,245,0.65)', fallbackFill: 'rgba(229,255,245,0.97)', border: 'rgba(7,26,61,0.10)', blur: 50, highlight: 'rgba(255,255,255,0.80)', shadow: 'md' },
    button: { fill: 'rgba(23,78,166,0.18)',   fallbackFill: 'rgba(23,78,166,0.88)',   border: 'rgba(23,78,166,0.40)', blur: 24, highlight: 'rgba(255,255,255,0.60)', shadow: 'sm' },
    input:  { fill: 'rgba(255,255,255,0.60)', fallbackFill: 'rgba(255,255,255,0.96)', border: 'rgba(7,26,61,0.18)', blur: 20, highlight: 'rgba(255,255,255,0.80)', shadow: 'sm' },
    modal:  { fill: 'rgba(255,255,255,0.78)', fallbackFill: 'rgba(255,255,255,0.99)', border: 'rgba(7,26,61,0.14)', blur: 60, highlight: 'rgba(255,255,255,0.90)', shadow: 'lg' },
  },
};
