import { neutrals, palette, semanticColors, type ThemeMode } from './colors';
import { glass } from './glass';
import { radius, spacing } from './spacing';
import { webFontStack } from './typography';

/** CSS custom properties for the admin web app. Injected at runtime so web and mobile share one source of truth. */
export function toCssVariables(mode: ThemeMode): string {
  const c = semanticColors[mode];
  const g = glass[mode];
  const lines: string[] = [
    `--font-sans: ${webFontStack};`,
    `--color-navy: ${palette.navy};`, `--color-blue: ${palette.blue};`, `--color-teal: ${palette.teal};`,
    `--color-mint: ${palette.mint};`, `--color-light: ${palette.light};`,
    `--color-bg: ${c.background};`,
    `--gradient-bg: linear-gradient(160deg, ${c.backgroundGradient.join(', ')});`,
    `--color-text: ${c.textPrimary};`, `--color-text-muted: ${c.textSecondary};`, `--color-text-on-accent: ${c.textOnAccent};`,
    `--color-accent: ${c.accent};`, `--color-accent-soft: ${c.accentSoft};`,
    `--color-border: ${c.border};`, `--color-divider: ${c.divider};`,
    `--color-success: ${c.success};`, `--color-warning: ${c.warning};`, `--color-danger: ${c.danger};`,
    `--color-neutral-900: ${neutrals.n900};`, `--color-neutral-100: ${neutrals.n100};`,
  ];
  for (const [k, v] of Object.entries(spacing)) lines.push(`--space-${k}: ${v}px;`);
  for (const [k, v] of Object.entries(radius)) lines.push(`--radius-${k}: ${v}px;`);
  for (const [k, v] of Object.entries(g)) {
    lines.push(`--glass-${k}-fill: ${v.fill};`, `--glass-${k}-fallback: ${v.fallbackFill};`,
      `--glass-${k}-border: ${v.border};`, `--glass-${k}-blur: ${Math.round(v.blur / 3)}px;`,
      `--glass-${k}-highlight: ${v.highlight};`);
  }
  return `:root[data-theme="${mode}"] {\n  ${lines.join('\n  ')}\n}`;
}
