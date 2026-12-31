import { common } from '@kit.AbilityKit';
/**
 * Reactive app chrome tokens, derived from the active paper theme (PaperThemeStore) so the
 * shelf, home, settings, stats and dialogs share the reading chrome's paper-and-ink language.
 * Backed by an @ObservedV2 singleton: switching a preset, custom swatch or light/dark mode
 * repaints every @ComponentV2 view that reads a token. Reading-page body colours stay in
 * ReaderThemes.ets and remain deliberately independent.
 */
import {
  paperDarkVariant, paperIsDark, paperMix, paperPreset, paperReadableOn, PaperThemeColors
} from './PaperInk';

@ObservedV2
class PaletteTokens {
  @Trace bg: string = '#F5F2E9';
  @Trace surface: string = '#FFFDF8';
  @Trace surfaceAlt: string = '#F1EDE2';
  @Trace accent: string = '#8C713C';
  @Trace warning: string = '#1FB3261E';
  @Trace accentSoft: string = '#EBDFC4';
  @Trace onAccent: string = '#FFFFFF';
  @Trace danger: string = '#B3261E';
  @Trace dangerSoft: string = '#2EB3261E';
  @Trace textPrimary: string = '#2B2925';
  @Trace textSecondary: string = '#7A7365';
  @Trace textTertiary: string = '#938B7D';
  @Trace hairline: string = '#EDE8DB';
  @Trace cardBorder: string = '#E2DCCB';
  @Trace cardShadow: string = '#00000000';
  @Trace segmentTrack: string = '#E9E4D6';
  @Trace tintGreen: string = '#8C8E5C';
  @Trace tintGreenSoft: string = '#E7E4C9';
  @Trace tintAmber: string = '#B08A4F';
  @Trace tintAmberSoft: string = '#F0E0C4';
  @Trace tintPurple: string = '#8E7E9C';
  @Trace tintPurpleSoft: string = '#E8E0EC';
  @Trace tintNeutralSoft: string = '#EFEADF';
  @Trace tintWarningSoft: string = '#2EB3261E';
  @Trace heatmapLevels: string[] = ['#EBDFC4', '#D9C393', '#BBA471', '#A98C50', '#8C713C'];
  @Trace glassTint: string = '#FFFDF8';
  /** Muted gold steps, used for hero washes, progress rails and active pills. */
  @Trace glowViolet: string = '#A98C50';
  @Trace glowMagenta: string = '#8C713C';
  @Trace glowPink: string = '#BBA471';
  @Trace glowIndigo: string = '#EBDFC4';
  @Trace glowDeep: string = '#F5F2E9';
  @Trace neonBorder: string = '#DBD2BB';
  @Trace neonGlow: string = '#EBDFC4';
  @Trace blueTop: string = '#A98C50';
  @Trace blueBottom: string = '#8C713C';

  readonly transparent: string = '#00000000';
  readonly glowCyan: string = '#EBDFC4';
  @Trace onCover: string = '#FFFFFF';
  @Trace systemBarDark: string = '#2B2925';
  readonly coverMuted: string = '#CCFFFFFF';
  readonly coverRule: string = '#55FFFFFF';
  readonly coverShadow: string = '#18000000';
}

export const Palette: PaletteTokens = new PaletteTokens();

/** Applies one paper palette to every app-side token, including readable foregrounds and tints. */
export function applyPaperPalette(c: PaperThemeColors): void {
  const dark = paperIsDark(c);
  const danger = dark ? '#FF8A93' : '#B3261E';
  const nature = dark ? ['#8FB89E', '#D9B77A', '#B4A6CC'] : ['#5F7F6A', '#B08A4F', '#8A7A9E'];
  const green = paperMix(nature[0], c.gold, 0.3);
  const amber = paperMix(nature[1], c.gold, 0.3);
  const purple = paperMix(nature[2], c.gold, 0.3);
  // Deepened accent and secondary ink keep AA contrast on both light and dark paper.
  const accent = paperMix(c.goldDeep, c.ink, 0.10);
  Palette.bg = c.paper;
  Palette.surface = c.card;
  Palette.surfaceAlt = c.cardAlt;
  Palette.accent = accent;
  Palette.accentSoft = c.goldSoft;
  Palette.onAccent = paperReadableOn(accent);
  Palette.onCover = paperReadableOn(c.gold);
  Palette.danger = danger;
  Palette.dangerSoft = paperMix(c.paper, danger, 0.16);
  Palette.warning = paperMix(c.paper, danger, 0.12);
  Palette.tintWarningSoft = Palette.warning;
  Palette.textPrimary = c.ink;
  Palette.textSecondary = paperMix(c.inkSoft, c.ink, 0.26);
  Palette.textTertiary = paperMix(c.inkFaint, c.ink, 0.36);
  Palette.hairline = c.hairline;
  Palette.cardBorder = paperMix(c.hairline, c.ink, 0.12);
  Palette.cardShadow = '#00000000';
  Palette.segmentTrack = c.track;
  Palette.glassTint = c.sheet;
  Palette.tintGreen = green;
  Palette.tintGreenSoft = paperMix(c.paper, green, 0.16);
  Palette.tintAmber = amber;
  Palette.tintAmberSoft = paperMix(c.paper, amber, 0.16);
  Palette.tintPurple = purple;
  Palette.tintPurpleSoft = paperMix(c.paper, purple, 0.16);
  Palette.tintNeutralSoft = paperMix(c.paper, c.ink, 0.05);
  Palette.heatmapLevels = [paperMix(c.paper, c.gold, 0.18), paperMix(c.paper, c.gold, 0.38),
    c.goldFill, c.gold, c.goldDeep];
  Palette.glowIndigo = c.goldSoft;
  Palette.glowViolet = c.gold;
  Palette.glowMagenta = c.goldDeep;
  Palette.glowPink = c.goldFill;
  Palette.glowDeep = c.paper;
  Palette.neonBorder = paperMix(c.hairline, c.gold, 0.35);
  Palette.neonGlow = paperMix(c.paper, c.gold, 0.2);
  Palette.blueTop = c.gold;
  Palette.blueBottom = c.goldDeep;
  Palette.systemBarDark = c.ink;
}

/** Legacy entry point kept for old app-theme ids: maps them onto the unified paper palettes. */
export function applyAppPalette(id: string, dark: boolean): void {
  const preset = paperPreset(legacyPresetId(id));
  applyPaperPalette(dark ? paperDarkVariant(preset.colors) : preset.colors);
}

function legacyPresetId(id: string): string {
  if (id === 'verdantInk' || id === 'forestMoss' || id === 'auroraMint') { return 'celadon'; }
  if (id === 'coralPaper' || id === 'berryCream' || id === 'sakuraNeon') { return 'rose'; }
  if (id === 'seaGlass' || id === 'oceanSlate' || id === 'amberInk') { return 'snow'; }
  return id === 'night' ? 'night' : 'paper';
}

/** Applies the in-app interface scale through the platform so every fp-based token follows it. */
export function applyUiFontScale(context: common.ApplicationContext | undefined, scale: number): void {
  try { context?.setFontSizeScale(scale); } catch (_) { /* Preview contexts may not expose the hook. */ }
}
