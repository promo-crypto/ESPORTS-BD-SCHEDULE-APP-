import type { HTMLAttributes } from 'react';

type Variant = 'card' | 'panel' | 'nav' | 'modal';

export function GlassCard({ variant = 'card', className = '', ...rest }: HTMLAttributes<HTMLDivElement> & { variant?: Variant }) {
  return <div className={`glass glass--${variant} ${className}`} {...rest} />;
}
