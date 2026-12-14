export interface Shadow {
  offsetY: number;
  blur: number;
  color: string;
  opacity: number;
  /** Android elevation. */
  elevation: number;
}
export const shadows = {
  sm: { offsetY: 2, blur: 8, color: '#020A1C', opacity: 0.18, elevation: 2 },
  md: { offsetY: 8, blur: 20, color: '#020A1C', opacity: 0.25, elevation: 6 },
  lg: { offsetY: 16, blur: 40, color: '#020A1C', opacity: 0.32, elevation: 12 },
} as const satisfies Record<string, Shadow>;
export type ShadowKey = keyof typeof shadows;
