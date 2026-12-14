import type { ExpoConfig } from 'expo/config';

const config: ExpoConfig = {
  name: 'ESPORTS BD',
  slug: 'esports-bd',
  scheme: 'esportsbd',
  version: '0.1.0',
  orientation: 'portrait',
  userInterfaceStyle: 'automatic',
  icon: './assets/icon.png',
  backgroundColor: '#071A3D',
  android: {
    package: 'bd.esports.app',
    adaptiveIcon: { foregroundImage: './assets/adaptive-icon.png', backgroundColor: '#071A3D' },
  },
  ios: { bundleIdentifier: 'bd.esports.app' },
  web: { bundler: 'metro', output: 'single', favicon: './assets/icon.png' },
  plugins: [
    'expo-router',
    ['expo-splash-screen', { backgroundColor: '#071A3D', image: './assets/splash.png', imageWidth: 160 }],
    'expo-font',
  ],
  extra: { eas: {} },
};
export default config;
