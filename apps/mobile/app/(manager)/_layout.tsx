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
      <Tabs.Screen name="dashboard" options={{ title: 'Home' }} />
      <Tabs.Screen name="roster" options={{ title: 'Roster' }} />
      <Tabs.Screen name="manage-tournaments" options={{ title: 'Tournaments' }} />
      <Tabs.Screen name="manager-schedule" options={{ title: 'Schedule' }} />
    </Tabs>
  );
}
