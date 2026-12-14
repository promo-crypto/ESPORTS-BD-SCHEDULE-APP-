import { Inter_400Regular } from '@expo-google-fonts/inter/400Regular';
import { Inter_500Medium } from '@expo-google-fonts/inter/500Medium';
import { Inter_600SemiBold } from '@expo-google-fonts/inter/600SemiBold';
import { fontWeights, helveticaNeue, interFonts, type TextVariant, textVariants } from '@esports-bd/design-tokens';
import { Platform, type TextStyle } from 'react-native';

/** Fonts bundled with the app (Inter is the cross-platform fallback). */
export const bundledFonts = { Inter_400Regular, Inter_500Medium, Inter_600SemiBold };

/** Helvetica Neue on iOS; bundled Inter on Android/web, since Helvetica Neue is not available there. */
export function fontFamilyFor(weight: keyof typeof fontWeights): string {
  return Platform.OS === 'ios' ? helveticaNeue : interFonts[weight];
}

export function textStyleFor(variant: TextVariant): TextStyle {
  const v = textVariants[variant];
  return {
    fontFamily: fontFamilyFor(v.weight),
    fontSize: v.fontSize,
    lineHeight: v.lineHeight,
    // on iOS the family is shared, so the weight must be set explicitly
    ...(Platform.OS === 'ios' ? { fontWeight: fontWeights[v.weight] } : null),
  };
}
