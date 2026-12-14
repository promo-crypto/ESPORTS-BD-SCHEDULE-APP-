import { View } from 'react-native';
import { GlassSurface } from '@/components/glass/GlassSurface';
import { AppText } from './AppText';
import { Screen } from './Screen';

/** Route stub used until the screen is built in Phase 03. */
export function PlaceholderScreen({ title }: { title: string }) {
  return (
    <Screen>
      <View style={{ flex: 1, justifyContent: 'center' }}>
        <GlassSurface style={{ padding: 24 }}>
          <AppText variant="title">{title}</AppText>
          <AppText muted style={{ marginTop: 8 }}>Screen arrives in Phase 03.</AppText>
        </GlassSurface>
      </View>
    </Screen>
  );
}
