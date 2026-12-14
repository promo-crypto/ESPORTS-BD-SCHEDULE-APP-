import { Tabs } from 'expo-router';
import { useTheme } from '@/theme';

export default function Layout() {
  const t = useTheme();
  return (
    <Tabs
      screenOptions={{
        headerShown: false,
        tabBarActiveTintColor: t.colors.accent,
        tabBarInactiveTintColor: t.colors.textSecondary,
        tabBarStyle: { backgroundColor: t.glass.nav.fallbackFill, borderTopColor: t.glass.nav.border },
      }}
    >
      <Tabs.Screen name="home" options={{ title: 'Home' }} />
      <Tabs.Screen name="browse" options={{ title: 'Tournaments' }} />
      <Tabs.Screen name="my-schedule" options={{ title: 'Schedule' }} />
      <Tabs.Screen name="my-team" options={{ title: 'Team' }} />
    </Tabs>
  );
}
