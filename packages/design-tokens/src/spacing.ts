/** 4pt spacing scale. */
export const spacing = { xxs: 2, xs: 4, sm: 8, md: 12, lg: 16, xl: 24, xxl: 32, xxxl: 48 } as const;
export const radius = { sm: 8, md: 12, lg: 16, xl: 24, xxl: 32, pill: 999 } as const;
export const breakpoints = { sm: 480, md: 768, lg: 1024, xl: 1280 } as const;
export type Spacing = keyof typeof spacing;
export type Radius = keyof typeof radius;
