export enum FontDomain { App = 'app', Reader = 'reader' }

export class FontOption {
  readonly id: string;
  readonly label: string;
  readonly family: string;
  readonly description: string;
  readonly custom: boolean;
  constructor(id: string, label: string, family: string, description: string, custom: boolean = false) {
    this.id = id; this.label = label; this.family = family; this.description = description; this.custom = custom;
  }
}

/**
 * Purely offline font catalog: system fonts, bundled open-source Chinese typefaces shipped in
 * rawfile/fonts, plus locally imported TTF/OTF records. No network access is ever required.
 */
export class FontCatalog {
  static readonly systemFamily: string = 'HarmonyOS Sans';
  static readonly system: FontOption = new FontOption('system', '系统字体', FontCatalog.systemFamily, '跟随系统默认字体');
  static readonly harmony: FontOption = new FontOption('harmony_os_sans', 'HarmonyOS Sans', 'HarmonyOS Sans', '鸿蒙原生字体，离线可用');
  static readonly wenkai: FontOption =
    new FontOption('wenkai', '霞鹜文楷', 'DuskGlowWenKai', '内置开源字体 · 温润手写感，适合长篇阅读');
  static readonly notoSerif: FontOption =
    new FontOption('noto_serif_sc', '思源宋体', 'DuskGlowNotoSerifSC', '内置开源字体 · 经典宋体，书卷气质');
  static readonly builtin: FontOption[] = [FontCatalog.wenkai, FontCatalog.notoSerif];
  static readonly allOptions: FontOption[] =
    [FontCatalog.system, FontCatalog.harmony, FontCatalog.wenkai, FontCatalog.notoSerif];
  static all(): FontOption[] { return FontCatalog.allOptions; }
  static forDomain(_domain: FontDomain): FontOption[] { return FontCatalog.allOptions; }
  /** Rawfile location of a bundled typeface, or an empty string for non-bundled fonts. */
  static rawfile(id: string): string {
    if (id === FontCatalog.wenkai.id) { return 'fonts/LXGWWenKaiLite-Regular.ttf'; }
    if (id === FontCatalog.notoSerif.id) { return 'fonts/NotoSerifSC.ttf'; }
    return '';
  }
}
