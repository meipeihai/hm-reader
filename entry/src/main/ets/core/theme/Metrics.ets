export class Spacing {
  static readonly xs: number = 4;
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly xl: number = 24;
  static readonly xxl: number = 32;
  static readonly pageBottom: number = 80;
}

export class Radius {
  static readonly glassBlur: number = 32;
  static readonly cover: number = 16;
  static readonly iconBadge: number = 12;
  static readonly card: number = 20;
  static readonly panel: number = 28;
  static readonly pill: number = 999;
  /** DuskGlow: generous sheet curvature for a softer, younger silhouette. */
  static readonly sheet: number = 32;
}

/**
 * Bottom-sheet content insets, mirroring the Flutter sheets. The height cap lives in
 * `ResponsiveLayout.sheetHeight` because it depends on the window, not on a constant.
 */
export class SheetMetrics {
  /** Side and bottom insets inside a sheet, matching the Flutter sheet padding. */
  static readonly inset: number = 16;
  static readonly bottomInset: number = 20;
}

/**
 * Compact, unified type scale (fp): 26 / 22 / 20 / 17 / 15 / 13 / 12 / 11 with 15fp body,
 * 12fp secondary floor and no oversized headings. All values follow the in-app interface scale.
 */
export class Type {
  static readonly display: number = 26;
  static readonly title: number = 22;
  static readonly pageTitle: number = 20;
  static readonly headline: number = 17;
  static readonly body: number = 15;
  static readonly label: number = 13;
  static readonly caption: number = 12;
  static readonly tab: number = 11;
}

export class Size {
  static readonly continueCover: number = 64;
  static readonly chartHeight: number = 112;
  static readonly chartBar: number = 16;
  static readonly minimumTouch: number = 44;
  static readonly navigationCompact: number = 56;
  static readonly icon: number = 24;
  static readonly smallIcon: number = 18;
  static readonly chevron: number = 16;
  static readonly iconBadge: number = 30;
  static readonly iconButton: number = 40;
  static readonly chipHeight: number = 32;
  static readonly search: number = 44;
  static readonly tabBar: number = 64;
  static readonly readerToolbar: number = 64;
  static readonly readerCapsule: number = 50;
  static readonly avatar: number = 48;
  static readonly previewCover: number = 120;
}

/** Compact previews still leave a full native touch target. */
export class ThemeSize {
  static readonly tileWidth: number = 112;
  static readonly tileHeight: number = 124;
  static readonly swatch: number = 44;
  static readonly rowPreview: number = 56;
  static readonly colorValue: number = 40;
  static readonly modeSelect: number = 152;
}

export class Motion {
  static readonly shortDuration: number = 180;
  static readonly response: number = 0.30;
  static readonly damping: number = 0.76;
  static readonly pressedScale: number = 0.95;
  static readonly pageDuration: number = 260;
}
