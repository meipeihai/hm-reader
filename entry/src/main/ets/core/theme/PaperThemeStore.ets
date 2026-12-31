import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  Paper, paperCustomColors, paperDarkVariant, paperFromReader, paperHex, paperIsDark, paperPreset, PAPER_ACCENTS,
  PAPER_INKS, PAPER_SURFACES, PaperThemeColors
} from './PaperInk';
import { applyPaperPalette } from './Palette';
import { AppearanceStore } from './AppearanceStore';

const PREF_NAME: string = 'reader_chrome_theme_v1';
const KEY_ID: string = 'preset';
const KEY_SURFACE: string = 'surface';
const KEY_ACCENT: string = 'accent';
const KEY_INK: string = 'ink';
const KEY_FOLLOW: string = 'followReader';

/**
 * Persisted paper theme for the entire app: reader chrome (Paper tokens) and every app page
 * (Palette tokens through applyPaperPalette). A preset or three custom swatches apply
 * immediately, so panels, docks, shelves and settings update without a restart. The light /
 * dark setting from AppearanceStore selects the dark variant of the same theme.
 */
@ObservedV2
export class PaperThemeStore {
  private static instance: PaperThemeStore | undefined = undefined;
  static get shared(): PaperThemeStore {
    if (!PaperThemeStore.instance) { PaperThemeStore.instance = new PaperThemeStore(); }
    return PaperThemeStore.instance;
  }

  @Trace themeId: string = 'paper';
  @Trace custom: boolean = false;
  @Trace surface: string = PAPER_SURFACES[0];
  @Trace accent: string = PAPER_ACCENTS[0];
  @Trace inkTone: string = PAPER_INKS[0];
  @Trace followReader: boolean = false;
  @Trace ready: boolean = false;
  private prefs: preferences.Preferences | undefined = undefined;

  /** Called once from EntryAbility before the first page is loaded. */
  async initialize(context: common.Context): Promise<void> {
    if (this.ready) { return; }
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREF_NAME });
      this.themeId = paperPreset(String(await this.prefs.get(KEY_ID, 'paper'))).id;
      this.custom = String(await this.prefs.get('custom', '0')) === '1';
      const base = paperPreset(this.themeId).colors;
      this.surface = paperHex(String(await this.prefs.get(KEY_SURFACE, base.paper)), base.paper);
      this.accent = paperHex(String(await this.prefs.get(KEY_ACCENT, base.gold)), base.gold);
      this.inkTone = paperHex(String(await this.prefs.get(KEY_INK, base.ink)), base.ink);
      this.followReader = String(await this.prefs.get(KEY_FOLLOW, '0')) === '1';
    } catch (_) {
      this.prefs = undefined;
      this.themeId = 'paper';
      this.custom = false;
      this.followReader = false;
    }
    this.ready = true;
    AppearanceStore.shared.setPaletteListener(() => { this.publish(); });
    this.publish();
  }

  /** Light/dark comes from AppearanceStore; dark mode uses the derived dark variant of the theme. */
  colors(): PaperThemeColors {
    const base = this.lightColors();
    return AppearanceStore.shared.appDark ? paperDarkVariant(base) : base;
  }

  private lightColors(): PaperThemeColors {
    if (this.followReader) { return paperFromReader(AppearanceStore.shared.readerPalette); }
    const preset = paperPreset(this.themeId).colors;
    return this.custom ? paperCustomColors(preset, this.surface, this.accent, this.inkTone) : preset;
  }

  /** Short label for headers and stat tiles: preset name, 自定义 or 跟随阅读主题. */
  themeLabel(): string {
    if (this.followReader) { return '跟随阅读主题'; }
    return this.custom ? '自定义' : paperPreset(this.themeId).label;
  }

  async setFollow(value: boolean): Promise<void> {
    this.followReader = value;
    this.publish();
    await this.save();
  }

  async setPreset(id: string): Promise<void> {
    const preset = paperPreset(id);
    this.themeId = preset.id;
    this.custom = false;
    this.followReader = false;
    this.surface = preset.colors.paper;
    this.accent = preset.colors.gold;
    this.inkTone = preset.colors.ink;
    this.publish();
    await this.save();
  }

  /** Draft swatches are previewed first; only Apply writes them to Preferences. */
  preview(surface: string, accent: string, inkTone: string): void {
    const base = paperPreset(this.themeId).colors;
    const draft = paperCustomColors(base, surface, accent, inkTone);
    this.applyColors(AppearanceStore.shared.appDark ? paperDarkVariant(draft) : draft);
  }

  async applyCustom(surface: string, accent: string, inkTone: string): Promise<void> {
    const base = paperPreset(this.themeId).colors;
    this.surface = paperHex(surface, base.paper);
    this.accent = paperHex(accent, base.gold);
    this.inkTone = paperHex(inkTone, base.ink);
    this.custom = true;
    this.followReader = false;
    this.publish();
    await this.save();
  }

  async reset(): Promise<void> {
    await this.setPreset('paper');
  }

  /** Drops an un-applied swatch preview and returns to the saved theme. */
  restore(): void {
    this.publish();
  }

  /** Re-applies the current tokens to both Paper (reader chrome) and Palette (app pages). */
  publish(): void {
    this.applyColors(this.colors());
  }

  private applyColors(colors: PaperThemeColors): void {
    Paper.apply(colors);
    applyPaperPalette(colors);
    AppearanceStore.shared.syncWindowMode(paperIsDark(colors));
    AppearanceStore.shared.refreshBars();
  }

  private async save(): Promise<void> {
    if (!this.prefs) { return; }
    try {
      await this.prefs.put(KEY_ID, this.themeId);
      await this.prefs.put('custom', this.custom ? '1' : '0');
      await this.prefs.put(KEY_SURFACE, this.surface);
      await this.prefs.put(KEY_ACCENT, this.accent);
      await this.prefs.put(KEY_INK, this.inkTone);
      await this.prefs.put(KEY_FOLLOW, this.followReader ? '1' : '0');
      await this.prefs.flush();
    } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
  }
}
