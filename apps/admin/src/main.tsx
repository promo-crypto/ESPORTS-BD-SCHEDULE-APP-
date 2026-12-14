import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { toCssVariables } from '@esports-bd/design-tokens';
import { App } from './app/App';
import { Providers } from './app/Providers';
import './styles/global.css';

// Design tokens are the single source of truth; inject them as CSS variables.
const style = document.createElement('style');
style.textContent = `${toCssVariables('dark')}\n${toCssVariables('light')}`;
document.head.appendChild(style);
const prefersLight = window.matchMedia('(prefers-color-scheme: light)').matches;
document.documentElement.dataset.theme = prefersLight ? 'light' : 'dark';

createRoot(document.getElementById('root')!).render(<StrictMode><Providers><App /></Providers></StrictMode>);
