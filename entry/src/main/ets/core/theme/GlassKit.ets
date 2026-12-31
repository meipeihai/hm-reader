import { uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { AppearanceStore, GlassStyle } from './AppearanceStore';
import { Palette, Radius } from './Tokens';
import {
  GlassSurfaceKind,
  GlassTier,
  resolveFallbackAlpha,
  resolveGlassStyleLevel,
  resolveGlassTier
} from './GlassPolicy';

export { GlassSurfaceKind, GlassTier, resolveGlassTier };

export interface GlassResolveOptions {
  liquidGlassEnabled?: boolean;
  style?: GlassStyle;
  opacity?: number;
}

/**
 * Single entry point for glass material resolution across the entire app.
 * Pages and widgets must never check API levels or tune blur parameters directly.
 */
export class GlassKit {
  static currentOptions(overrides?: GlassResolveOptions): GlassResolveOptions {
    const store = AppearanceStore.shared;
    return {
      liquidGlassEnabled: overrides?.liquidGlassEnabled !== undefined
        ? overrides.liquidGlassEnabled
        : store.liquidGlassEnabled,
      style: overrides?.style ?? store.glassStyle,
      opacity: overrides?.opacity ?? store.glassOpacity
    };
  }

  static tier(overrides?: GlassResolveOptions): GlassTier {
    const opts = GlassKit.currentOptions(overrides);
    const api26 = deviceInfo.apiAvailable('26.0.0');
    const supported = api26 ? uiMaterial.isImmersiveMaterialSupported() : false;
    return resolveGlassTier(api26, supported, opts.liquidGlassEnabled !== false);
  }

  static material(kind: GlassSurfaceKind = 'panel',
    overrides?: GlassResolveOptions): uiMaterial.ImmersiveMaterial | undefined {
    if (GlassKit.tier(overrides) !== 'material') {
      return undefined;
    }
    const opts = GlassKit.currentOptions(overrides);
    const level = resolveGlassStyleLevel(kind, opts.style);
    const isHeader = kind === 'header';
    return new uiMaterial.ImmersiveMaterial({
      style: GlassKit.toImmersiveStyle(level),
      colorInvert: !isHeader,
      interactive: !isHeader,
      applyShadow: !isHeader,
      lightEffect: { color: undefined }
    });
  }

  static blurStyle(kind: GlassSurfaceKind = 'panel', overrides?: GlassResolveOptions): BlurStyle {
    const opts = GlassKit.currentOptions(overrides);
    if (opts.liquidGlassEnabled === false) {
      return BlurStyle.NONE;
    }
    const level = resolveGlassStyleLevel(kind, opts.style);
    if (level === 'thin') { return BlurStyle.COMPONENT_THIN; }
    if (level === 'regular') { return BlurStyle.COMPONENT_REGULAR; }
    return BlurStyle.COMPONENT_THICK;
  }

  static titleBlur(overrides?: GlassResolveOptions): BlurStyle {
    return GlassKit.blurStyle('header', overrides);
  }

  static fallbackColor(overrides?: GlassResolveOptions): string {
    const opts = GlassKit.currentOptions(overrides);
    const alpha = resolveFallbackAlpha(opts.opacity);
    return `rgba(120, 120, 128, ${alpha.toFixed(2)})`;
  }

  /** Blur radius grows with opacity so every slider step is visibly different. */
  static blurRadius(overrides?: GlassResolveOptions): number {
    const opts = GlassKit.currentOptions(overrides);
    const opacity = typeof opts.opacity === 'number' && Number.isFinite(opts.opacity) ?
      Math.min(1, Math.max(0.1, opts.opacity)) : 0.72;
    if (opts.liquidGlassEnabled === false) { return 0; }
    return Math.round(8 + Radius.glassBlur * 1.4 * opacity);
  }

  /** Saturation and brightness enhance the frosted look at higher opacity. */
  static saturation(overrides?: GlassResolveOptions): number {
    const opts = GlassKit.currentOptions(overrides);
    const opacity = typeof opts.opacity === 'number' && Number.isFinite(opts.opacity) ?
      Math.min(1, Math.max(0.1, opts.opacity)) : 0.72;
    return Math.round((1.02 + 0.42 * opacity) * 100) / 100;
  }

  static brightness(overrides?: GlassResolveOptions): number {
    const opts = GlassKit.currentOptions(overrides);
    const opacity = typeof opts.opacity === 'number' && Number.isFinite(opts.opacity) ?
      Math.min(1, Math.max(0.1, opts.opacity)) : 0.72;
    return Math.round((0.98 + 0.06 * opacity) * 100) / 100;
  }

  /** Strength of the 1vp top-edge highlight drawn on glass panels. */
  static highlightAlpha(overrides?: GlassResolveOptions): number {
    const opts = GlassKit.currentOptions(overrides);
    const opacity = typeof opts.opacity === 'number' && Number.isFinite(opts.opacity) ?
      Math.min(1, Math.max(0.1, opts.opacity)) : 0.72;
    return Math.round((0.08 + 0.34 * opacity) * 100) / 100;
  }

  /** Top-edge highlight colour for a glass panel, scaled by opacity. */
  static highlightColor(overrides?: GlassResolveOptions): string {
    return `rgba(255, 255, 255, ${GlassKit.highlightAlpha(overrides).toFixed(2)})`;
  }

  /** Unified backgroundEffect options for surfaces that cannot use systemMaterial. */
  static backgroundEffect(color: ResourceColor, overrides?: GlassResolveOptions): BackgroundEffectOptions {
    return {
      radius: GlassKit.blurRadius(overrides),
      saturation: GlassKit.saturation(overrides),
      brightness: GlassKit.brightness(overrides),
      color: color
    };
  }

  /** Theme-surface tint that follows the user's glass-opacity slider. */
  static surfaceTint(overrides?: GlassResolveOptions): string {
    const opts = GlassKit.currentOptions(overrides);
    const raw = (Palette.surface || '#FFFFFF').replace('#', '');
    const hex = /^[0-9a-fA-F]{6}/.test(raw) ? raw.slice(0, 6) : 'FFFFFF';
    const alpha = typeof opts.opacity === 'number' && Number.isFinite(opts.opacity) ?
      Math.min(1, Math.max(0.04, opts.opacity)) : 0.72;
    const r = parseInt(hex.slice(0, 2), 16);
    const g = parseInt(hex.slice(2, 4), 16);
    const b = parseInt(hex.slice(4, 6), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha.toFixed(2)})`;
  }

  private static toImmersiveStyle(level: 'thin' | 'regular' | 'thick'): uiMaterial.ImmersiveStyle {
    if (level === 'thin') { return uiMaterial.ImmersiveStyle.THIN; }
    if (level === 'regular') { return uiMaterial.ImmersiveStyle.REGULAR; }
    return uiMaterial.ImmersiveStyle.THICK;
  }
}
