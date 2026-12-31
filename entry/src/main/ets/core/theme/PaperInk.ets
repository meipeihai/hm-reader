/**
 * Paper-and-ink UI language shared by the whole app: warm rice-paper surfaces, olive-gold
 * accents and restrained ink text. The tokens are observable so both the reading chrome and
 * every app page re-theme at runtime; the reading page body still owns its colours through
 * ReaderThemes. No surface uses a drop shadow: depth comes from hairlines and warm colour
 * steps instead, which keeps text crisp on a paper surface.
 */
import { ReaderPalette } from './ReaderThemes';

export interface PaperThemeColors {
  paper: string;
  sheet: string;
  card: string;
  cardAlt: string;
  track: string;
  gold: string;
  goldDeep: string;
  goldSoft: string;
  goldFill: string;
  ink: string;
  inkSoft: string;
  inkFaint: string;
  hairline: string;
  white: string;
  dock: string;
}

export interface PaperThemePreset {
  id: string;
  label: string;
  colors: PaperThemeColors;
}

/** Flat palette steps: every preset lists all tokens so switching never leaves a stale colour. */
export const PAPER_THEME_PRESETS: PaperThemePreset[] = [
  {
    id: 'paper', label: '纸墨金', colors: {
      paper: '#F5F2E9', sheet: '#F7F4EC', card: '#FFFDF8', cardAlt: '#F1EDE2',
      track: '#E9E4D6', gold: '#A98C50', goldDeep: '#8C713C', goldSoft: '#EBDFC4',
      goldFill: '#BBA471', ink: '#2B2925', inkSoft: '#7A7365', inkFaint: '#AAA294',
      hairline: '#EDE8DB', white: '#FFFFFF', dock: '#2E2C28'
    }
  },
  {
    id: 'snow', label: '素白', colors: {
      paper: '#F7F8F8', sheet: '#FAFBFB', card: '#FFFFFF', cardAlt: '#EFF1F1',
      track: '#E4E8E8', gold: '#5F7F7B', goldDeep: '#45615E', goldSoft: '#DCE9E7',
      goldFill: '#89A5A1', ink: '#252B2A', inkSoft: '#6E7A79', inkFaint: '#9FA9A8',
      hairline: '#E8ECEB', white: '#FFFFFF', dock: '#2C3432'
    }
  },
  {
    id: 'celadon', label: '青瓷', colors: {
      paper: '#EDF3EE', sheet: '#F1F6F1', card: '#FBFEFA', cardAlt: '#E3EDE5',
      track: '#DAE7DC', gold: '#4C7C62', goldDeep: '#365D47', goldSoft: '#D5E8DA',
      goldFill: '#7FA98C', ink: '#22302A', inkSoft: '#677A6E', inkFaint: '#98A99E',
      hairline: '#DFEAE1', white: '#FFFFFF', dock: '#263A2E'
    }
  },
  {
    id: 'rose', label: '胭脂', colors: {
      paper: '#F8F0EC', sheet: '#FBF4F0', card: '#FFFBF8', cardAlt: '#F3E6E0',
      track: '#EDDCD5', gold: '#B4756B', goldDeep: '#8E564E', goldSoft: '#F1DCD5',
      goldFill: '#C99A90', ink: '#332724', inkSoft: '#84706A', inkFaint: '#B19F99',
      hairline: '#F0E3DD', white: '#FFFFFF', dock: '#3A2926'
    }
  },
  {
    id: 'night', label: '夜墨', colors: {
      paper: '#22242A', sheet: '#272A31', card: '#2F333B', cardAlt: '#353A43',
      track: '#3D424C', gold: '#C8A96A', goldDeep: '#E0C48C', goldSoft: '#4A4233',
      goldFill: '#A78C57', ink: '#F0EDE4', inkSoft: '#B9B5AB', inkFaint: '#8B887F',
      hairline: '#3B4049', white: '#F4F1E8', dock: '#15171B'
    }
  }
];

/** Mirrors the active ReaderPalette so panels, docks and capsules follow the reading theme. */
export function paperFromReader(palette: ReaderPalette): PaperThemeColors {
  const dark = palette.dark;
  return {
    paper: palette.background,
    sheet: palette.surface,
    card: palette.surface,
    cardAlt: palette.controlFill,
    track: palette.border,
    gold: palette.accent,
    goldDeep: paperMix(palette.accent, palette.text, 0.28),
    goldSoft: paperMix(palette.surface, palette.accent, 0.24),
    goldFill: paperMix(palette.surface, palette.accent, 0.6),
    ink: palette.text,
    inkSoft: palette.secondaryText,
    inkFaint: paperMix(palette.secondaryText, palette.surface, 0.35),
    hairline: palette.border,
    white: dark ? paperMix(palette.surface, '#FFFFFF', 0.12) : '#FFFFFF',
    dock: dark ? paperMix(palette.surface, '#000000', 0.3) : paperMix(palette.text, '#FFFFFF', 0.2)
  };
}

/** Colour swatches offered for a custom panel theme. */
export const PAPER_SURFACES: string[] = [
  '#F5F2E9', '#FBFBF9', '#EDF3EE', '#F8F0EC', '#EEF2F8', '#F3EEF8', '#E9E4D6', '#272A31'
];
export const PAPER_ACCENTS: string[] = [
  '#A98C50', '#5F7F7B', '#4C7C62', '#B4756B', '#6C7FB0', '#9274A8', '#C08A46', '#C8A96A'
];
export const PAPER_INKS: string[] = [
  '#2B2925', '#252B2A', '#22302A', '#332724', '#3A3A45', '#1E2126', '#F0EDE4', '#4A4640'
];

export function paperPreset(id: string): PaperThemePreset {
  for (const preset of PAPER_THEME_PRESETS) {
    if (preset.id === id) { return preset; }
  }
  return PAPER_THEME_PRESETS[0];
}

/** Guards against malformed persisted colours before they reach any ArkUI colour setter. */
export function paperHex(value: string, fallback: string): string {
  return /^#[0-9A-Fa-f]{6}$/.test(value) ? value.toUpperCase() : fallback;
}

function channel(hex: string, start: number): number {
  return parseInt(hex.slice(start, start + 2), 16);
}

function toHex(value: number): string {
  const bounded = Math.max(0, Math.min(255, Math.round(value)));
  return bounded.toString(16).padStart(2, '0').toUpperCase();
}

/** Linear blend of two hex colours; ratio 0 keeps `base`, 1 keeps `other`. */
export function paperMix(base: string, other: string, ratio: number): string {
  const amount = Math.max(0, Math.min(1, ratio));
  const a = paperHex(base, '#FFFFFF');
  const b = paperHex(other, '#000000');
  return '#' + toHex(channel(a, 1) + (channel(b, 1) - channel(a, 1)) * amount) +
    toHex(channel(a, 3) + (channel(b, 3) - channel(a, 3)) * amount) +
    toHex(channel(a, 5) + (channel(b, 5) - channel(a, 5)) * amount);
}

/** Relative luminance (WCAG) used for dark detection and readable foreground choice. */
export function paperLuminance(value: string): number {
  const hex = paperHex(value, '#FFFFFF');
  const linear = (c: number): number => {
    const v = c / 255;
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * linear(channel(hex, 1)) + 0.7152 * linear(channel(hex, 3)) + 0.0722 * linear(channel(hex, 5));
}

/** True when the palette's paper surface is dark enough to need light ink. */
export function paperIsDark(colors: PaperThemeColors): boolean {
  return paperLuminance(colors.paper) < 0.22;
}

/** Dark counterpart of a light palette; keeps the accent hue and lifts it for dark surfaces. */
export function paperDarkVariant(colors: PaperThemeColors): PaperThemeColors {
  if (paperIsDark(colors)) { return colors; }
  const accent = colors.gold;
  const surface = paperMix('#272A31', accent, 0.05);
  const gold = paperMix(accent, '#FFFFFF', 0.22);
  return {
    paper: paperMix('#22242A', accent, 0.05),
    sheet: surface,
    card: paperMix('#2F333B', accent, 0.06),
    cardAlt: paperMix('#353A43', accent, 0.06),
    track: paperMix('#3D424C', accent, 0.05),
    gold,
    goldDeep: paperMix(gold, '#FFFFFF', 0.24),
    goldSoft: paperMix(surface, accent, 0.24),
    goldFill: paperMix(surface, accent, 0.6),
    ink: '#F0EDE4',
    inkSoft: '#B9B5AB',
    inkFaint: '#8B887F',
    hairline: paperMix('#3B4049', accent, 0.05),
    white: '#F4F1E8',
    dock: '#15171B'
  };
}

/** Readable foreground (white or deep ink) with the higher contrast on `background`. */
export function paperReadableOn(background: string): string {
  const l = paperLuminance(background);
  const white = 1.05 / (l + 0.05);
  const dark = (l + 0.05) / (paperLuminance('#1B1916') + 0.05);
  return white >= dark ? '#FFFFFF' : '#1B1916';
}

/** Custom themes keep the preset's geometry and derive every step from three choices. */
export function paperCustomColors(base: PaperThemeColors, surface: string,
  accent: string, inkTone: string): PaperThemeColors {
  const bg = paperHex(surface, base.paper);
  const hi = paperHex(accent, base.gold);
  const darkBg = paperLuminance(bg) < 0.22;
  let fg = paperHex(inkTone, base.ink);
  // Never let a mismatched pair (dark ink on dark paper or light ink on light paper) hide text.
  if (darkBg && paperLuminance(fg) < 0.35) { fg = '#F0EDE4'; }
  if (!darkBg && paperLuminance(fg) > 0.45) { fg = '#2B2925'; }
  if (darkBg) {
    // Dark custom surface: lift cards and ink steps toward white instead of washing them out.
    return {
      paper: bg,
      sheet: paperMix(bg, '#FFFFFF', 0.035),
      card: paperMix(bg, '#FFFFFF', 0.07),
      cardAlt: paperMix(bg, '#FFFFFF', 0.11),
      track: paperMix(bg, '#FFFFFF', 0.15),
      gold: hi,
      goldDeep: paperMix(hi, '#FFFFFF', 0.22),
      goldSoft: paperMix(bg, hi, 0.24),
      goldFill: paperMix(bg, hi, 0.6),
      ink: fg,
      inkSoft: paperMix(bg, fg, 0.74),
      inkFaint: paperMix(bg, fg, 0.5),
      hairline: paperMix(bg, fg, 0.14),
      white: paperMix(bg, '#FFFFFF', 0.9),
      dock: paperMix(fg, '#000000', 0.88)
    };
  }
  return {
    paper: bg,
    sheet: paperMix(bg, '#FFFFFF', 0.4),
    card: paperMix(bg, '#FFFFFF', 0.82),
    cardAlt: paperMix(bg, fg, 0.05),
    track: paperMix(bg, fg, 0.1),
    gold: hi,
    goldDeep: paperMix(hi, fg, 0.28),
    goldSoft: paperMix(bg, hi, 0.24),
    goldFill: paperMix(bg, hi, 0.6),
    ink: fg,
    inkSoft: paperMix(bg, fg, 0.55),
    inkFaint: paperMix(bg, fg, 0.42),
    hairline: paperMix(bg, fg, 0.09),
    white: paperMix(bg, '#FFFFFF', 0.92),
    dock: paperMix(fg, '#000000', 0.88)
  };
}

/** Observable chrome tokens; every Paper.* read inside a component re-renders on apply(). */
@ObservedV2
export class PaperTokens {
  @Trace paper: string = '#F5F2E9';
  @Trace sheet: string = '#F7F4EC';
  @Trace card: string = '#FFFDF8';
  @Trace cardAlt: string = '#F1EDE2';
  @Trace track: string = '#E9E4D6';
  @Trace gold: string = '#A98C50';
  @Trace goldDeep: string = '#8C713C';
  @Trace goldSoft: string = '#EBDFC4';
  @Trace goldFill: string = '#BBA471';
  @Trace ink: string = '#2B2925';
  @Trace inkSoft: string = '#7A7365';
  @Trace inkFaint: string = '#AAA294';
  @Trace hairline: string = '#EDE8DB';
  @Trace white: string = '#FFFFFF';
  @Trace dock: string = '#2E2C28';
  /** Readable text/icon colour drawn on top of gold surfaces. */
  @Trace onGold: string = '#FFFFFF';
  @Trace radiusCard: number = 16;
  @Trace radiusChip: number = 14;
  @Trace rowHeight: number = 44;
  @Trace sliderHeight: number = 30;
  @Trace bubble: number = 34;

  apply(colors: PaperThemeColors): void {
    this.paper = colors.paper;
    this.sheet = colors.sheet;
    this.card = colors.card;
    this.cardAlt = colors.cardAlt;
    this.track = colors.track;
    this.gold = colors.gold;
    this.goldDeep = colors.goldDeep;
    this.goldSoft = colors.goldSoft;
    this.goldFill = colors.goldFill;
    this.ink = colors.ink;
    this.inkSoft = colors.inkSoft;
    this.inkFaint = colors.inkFaint;
    this.hairline = colors.hairline;
    this.white = colors.white;
    this.dock = colors.dock;
    this.onGold = paperReadableOn(colors.gold);
  }
}

export const Paper: PaperTokens = new PaperTokens();
