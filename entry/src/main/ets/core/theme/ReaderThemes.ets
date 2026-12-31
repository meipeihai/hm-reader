import { CustomTheme } from '@kit.ArkUI';

/** Reader colors match Flutter's ReaderThemes; the app keeps its own system resources. */
export class ReaderPalette {
  readonly id: string;
  readonly label: string;
  readonly dark: boolean;
  readonly background: string;
  readonly text: string;
  readonly secondaryText: string;
  readonly surface: string;
  readonly controlBar: string;
  readonly controlFill: string;
  readonly accent: string;
  readonly onAccent: string;
  readonly border: string;
  constructor(id: string, label: string, dark: boolean, background: string, text: string, secondaryText: string,
    surface: string, controlBar: string, controlFill: string, accent: string, onAccent: string, border: string) {
    this.id = id; this.label = label; this.dark = dark; this.background = background; this.text = text;
    this.secondaryText = secondaryText; this.surface = surface; this.controlBar = controlBar;
    this.controlFill = controlFill; this.accent = accent; this.onAccent = onAccent; this.border = border;
  }

  /** Renders one palette colour with an alpha channel; malformed input falls back to accent. */
  rgba(hex: string, alpha: number): string {
    const clean = (hex || '').replace('#', '');
    const value = /^[0-9a-fA-F]{6}$/.test(clean) ? clean : this.accent.replace('#', '');
    const r = parseInt(value.slice(0, 2), 16);
    const g = parseInt(value.slice(2, 4), 16);
    const b = parseInt(value.slice(4, 6), 16);
    return `rgba(${r}, ${g}, ${b}, ${Math.min(1, Math.max(0, alpha)).toFixed(2)})`;
  }

  /** Soft accent wash used for selected tabs, value chips and active cards. */
  accentTint(alpha: number = 0.16): string {
    return this.rgba(this.accent, alpha);
  }

  /**
   * Translucent tint for reader chrome layered over blurred page content. Falls back to an
   * opaque surface when liquid glass is off; honours the user's glass opacity down to 0.10.
   */
  glassTint(opacity: number, useSurface: boolean = false): string {
    const safe = Number.isFinite(opacity) ? Math.min(1, Math.max(0.10, opacity)) : 0.86;
    return this.rgba(useSurface ? this.surface : this.controlBar, safe);
  }

  theme(): CustomTheme {
    return { colors: {
      brand: this.accent, fontPrimary: this.text, fontSecondary: this.secondaryText,
      fontTertiary: this.secondaryText, fontEmphasize: this.accent, fontOnPrimary: this.onAccent,
      iconPrimary: this.text, iconSecondary: this.secondaryText, iconEmphasize: this.accent,
      backgroundPrimary: this.background, backgroundSecondary: this.surface,
      compBackgroundPrimary: this.surface, compBackgroundSecondary: this.controlFill,
      compBackgroundTertiary: this.controlBar, compBackgroundEmphasize: this.accent,
      compDivider: this.border
    } };
  }
}

export class ReaderThemes {
  static readonly day: ReaderPalette = new ReaderPalette('day', '白天', false,
    '#FFFFFF', '#202124', '#666A70', '#FFFFFF', '#F7F7F8', '#E8EAED', '#3F63B8', '#FFFFFF', '#D5D8DD');
  static readonly mist: ReaderPalette = new ReaderPalette('mist', '晨雾', false,
    '#F3F5F7', '#27313A', '#525E68', '#F9FAFB', '#E8EDF1', '#D8E0E7', '#55758E', '#FFFFFF', '#C3CDD5');
  static readonly green: ReaderPalette = new ReaderPalette('green', '护眼', false,
    '#E9F1E5', '#263126', '#4C5B4C', '#F0F6ED', '#DDE9D8', '#C9DBC2', '#527451', '#FFFFFF', '#AFC2A9');
  static readonly rose: ReaderPalette = new ReaderPalette('rose', '豆沙', false,
    '#F4E8E7', '#3A292B', '#664F52', '#FAF1F0', '#EBDAD9', '#DEC7C7', '#8B5A60', '#FFFFFF', '#C9AEAF');
  static readonly parchment: ReaderPalette = new ReaderPalette('parchment', '牛皮纸', false,
    '#DDC99F', '#38291C', '#3D2C1C', '#E7D4AC', '#CAB184', '#B99A69', '#70451F', '#FFF7E7', '#92754F');
  static readonly navy: ReaderPalette = new ReaderPalette('navy', '深蓝', true,
    '#15202B', '#DDE7F0', '#AAB9C7', '#1B2A38', '#223443', '#304A5E', '#85B7D6', '#102330', '#526A7C');
  static readonly night: ReaderPalette = new ReaderPalette('night', '黑夜', true,
    '#151816', '#EAE5D9', '#B9B3A7', '#202420', '#272C27', '#3B433A', '#D4B77E', '#2B2112', '#596057');
  static readonly pureBlack: ReaderPalette = new ReaderPalette('pureBlack', '纯黑', true,
    '#000000', '#F2F2F2', '#B8B8B8', '#000000', '#101010', '#202020', '#E2E2E2', '#000000', '#4A4A4A');

  /** DuskGlow signature reading themes: neon-accented dark surfaces plus a soft lavender paper. */
  static readonly duskGlow: ReaderPalette = new ReaderPalette('duskGlow', '电光夜幕', true,
    '#0D0F24', '#EAE6FF', '#A9A2CC', '#171B3A', '#1D2247', '#2A2F5C', '#C084FC', '#1B0B2E', '#333A6E');
  static readonly neonViolet: ReaderPalette = new ReaderPalette('neonViolet', '霓虹紫夜', true,
    '#160E2A', '#F3E8FF', '#B9A3D9', '#22143F', '#2B1950', '#3B2568', '#F0ABFC', '#1B0B2E', '#4A2C7A');
  static readonly twilightPaper: ReaderPalette = new ReaderPalette('twilightPaper', '暮光纸', false,
    '#F6F3FF', '#241E3B', '#5B5478', '#FDFBFF', '#EDE8FA', '#E2DBF4', '#7C3AED', '#FFFFFF', '#D9D1EE');

  /** Additional paper and night palettes added for wider default choice. */
  static readonly celadon: ReaderPalette = new ReaderPalette('celadon', '青瓷', false,
    '#E8F0EC', '#22372F', '#4E665B', '#F1F7F3', '#D9E8DF', '#C6DBCF', '#3E7C68', '#FFFFFF', '#A9C6B8');
  static readonly sepiaInk: ReaderPalette = new ReaderPalette('sepiaInk', '旧书墨', false,
    '#EFE4CF', '#3B2F22', '#6B5943', '#F7EFDD', '#E2D2B4', '#D0BC97', '#8A6234', '#FFF9EC', '#B39B74');
  static readonly moonWhite: ReaderPalette = new ReaderPalette('moonWhite', '月白', false,
    '#F5F8FC', '#252C38', '#556073', '#FAFCFF', '#E7EDF5', '#D5DFEB', '#4A6FA5', '#FFFFFF', '#B9C8DA');
  static readonly graphite: ReaderPalette = new ReaderPalette('graphite', '石墨', true,
    '#2A2E33', '#E6E8EA', '#AFB6BC', '#31363C', '#3A4047', '#4C545C', '#9FC5E8', '#18232C', '#69747C');
  static readonly inkBlue: ReaderPalette = new ReaderPalette('inkBlue', '墨蓝', true,
    '#101C2E', '#DCE7F5', '#9FB3CC', '#17263C', '#1E3250', '#2C4668', '#7AA7D9', '#0B1728', '#516E90');
  static readonly coffeeNight: ReaderPalette = new ReaderPalette('coffeeNight', '咖啡夜', true,
    '#1F1A16', '#EDE1D2', '#B9AB99', '#2A231C', '#332B22', '#463A2D', '#D9A86C', '#241A10', '#6E5D49');

  static all(systemDark: boolean): ReaderPalette[] {
    const source = systemDark ? ReaderThemes.duskGlow : ReaderThemes.twilightPaper;
    return [new ReaderPalette('system', '跟随系统', source.dark, source.background, source.text,
      source.secondaryText, source.surface, source.controlBar, source.controlFill, source.accent,
      source.onAccent, source.border), ReaderThemes.duskGlow, ReaderThemes.neonViolet,
      ReaderThemes.twilightPaper, ReaderThemes.day, ReaderThemes.mist, ReaderThemes.green,
      ReaderThemes.rose, ReaderThemes.parchment, ReaderThemes.celadon, ReaderThemes.sepiaInk,
      ReaderThemes.moonWhite, ReaderThemes.navy, ReaderThemes.graphite, ReaderThemes.inkBlue,
      ReaderThemes.night, ReaderThemes.coffeeNight, ReaderThemes.pureBlack];
  }

  static resolve(id: string, systemDark: boolean, custom: ReaderPalette[] = []): ReaderPalette {
    return custom.find((theme: ReaderPalette) => theme.id === id) ??
      ReaderThemes.all(systemDark).find((theme: ReaderPalette) => theme.id === id) ?? ReaderThemes.day;
  }
}
