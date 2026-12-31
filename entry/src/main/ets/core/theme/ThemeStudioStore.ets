import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ImageAssets } from './ImageAssets';
import { LocalFiles } from '../files/LocalFiles';

/** Default application display name; users may replace it in 应用形象与背景. */
export const DEFAULT_APP_NAME: string = 'harmony-reader';
export const APP_NAME_MAX_LENGTH: number = 12;
export const BACKGROUND_OPACITY_MIN: number = 0.1;
export const BACKGROUND_OPACITY_MAX: number = 1;
export const BACKGROUND_OPACITY_DEFAULT: number = 0.82;
export const READER_BACKGROUND_OPACITY_MIN: number = 0.1;
export const READER_BACKGROUND_OPACITY_MAX: number = 1;
export const READER_BACKGROUND_OPACITY_DEFAULT: number = 0.68;

/** Persisted personalisation payload; every field is read back defensively. */
export interface ThemeStudioState {
  version: number;
  backgroundImage: string;
  backgroundOpacity: number;
  readerBackgroundImage: string;
  readerBackgroundOpacity: number;
  appName: string;
  appIcon: string;
}

export function defaultThemeStudioState(): ThemeStudioState {
  return {
    version: 2,
    backgroundImage: '',
    backgroundOpacity: BACKGROUND_OPACITY_DEFAULT,
    readerBackgroundImage: '',
    readerBackgroundOpacity: READER_BACKGROUND_OPACITY_DEFAULT,
    appName: '',
    appIcon: ''
  };
}

export function serializeThemeStudioState(state: ThemeStudioState): string {
  return JSON.stringify(state);
}

export function clampBackgroundOpacity(value: number): number {
  if (!Number.isFinite(value)) { return BACKGROUND_OPACITY_DEFAULT; }
  return Math.min(BACKGROUND_OPACITY_MAX, Math.max(BACKGROUND_OPACITY_MIN, Math.round(value * 100) / 100));
}

export function clampReaderBackgroundOpacity(value: number): number {
  if (!Number.isFinite(value)) { return READER_BACKGROUND_OPACITY_DEFAULT; }
  return Math.min(READER_BACKGROUND_OPACITY_MAX, Math.max(READER_BACKGROUND_OPACITY_MIN, Math.round(value * 100) / 100));
}

/** Trims control characters and limits the visible name; empty falls back to the default. */
export function normalizeAppName(value: string): string {
  const cleaned = (value ?? '').replace(/[\u0000-\u001F\u007F]/g, '').replace(/\s+/g, ' ').trim();
  return cleaned.slice(0, APP_NAME_MAX_LENGTH);
}

function normalizePath(value: string, directory: string): string {
  if (!value || !value.startsWith('file://')) { return ''; }
  const path = value.slice(7);
  return path.startsWith(`${directory}/`) && !path.includes('..') ? value : '';
}

export function restoreThemeStudioState(raw: string, directory: string = ''): ThemeStudioState {
  if (!raw) { throw new Error('Empty personalisation data'); }
  if (raw.length > 16384) { throw new Error('Personalisation data too large'); }
  const state = JSON.parse(raw) as ThemeStudioState;
  if (!state || typeof state !== 'object') { throw new Error('Invalid personalisation data'); }
  const defaults = defaultThemeStudioState();
  return {
    version: 2,
    backgroundImage: directory ? normalizePath(state.backgroundImage, directory) : defaults.backgroundImage,
    backgroundOpacity: typeof state.backgroundOpacity === 'number' ?
      clampBackgroundOpacity(state.backgroundOpacity) : defaults.backgroundOpacity,
    readerBackgroundImage: directory ? normalizePath(state.readerBackgroundImage, directory) : defaults.readerBackgroundImage,
    readerBackgroundOpacity: typeof state.readerBackgroundOpacity === 'number' ?
      clampReaderBackgroundOpacity(state.readerBackgroundOpacity) : defaults.readerBackgroundOpacity,
    appName: typeof state.appName === 'string' ? normalizeAppName(state.appName) : defaults.appName,
    appIcon: directory ? normalizePath(state.appIcon, directory) : defaults.appIcon
  };
}

/**
 * Personalisation outside the colour palettes: theme background image, its opacity,
 * and the in-app application name/icon. Assets live in filesDir/theme and are
 * replaced atomically so an interrupted save cannot leave a dangling path.
 */
@ObservedV2
export class ThemeStudioStore {
  private static instance: ThemeStudioStore | undefined = undefined;
  static get shared(): ThemeStudioStore {
    if (!ThemeStudioStore.instance) { ThemeStudioStore.instance = new ThemeStudioStore(); }
    return ThemeStudioStore.instance;
  }
  @Trace backgroundImage: string = '';
  @Trace backgroundOpacity: number = BACKGROUND_OPACITY_DEFAULT;
  @Trace readerBackgroundImage: string = '';
  @Trace readerBackgroundOpacity: number = READER_BACKGROUND_OPACITY_DEFAULT;
  @Trace appName: string = '';
  @Trace appIcon: string = '';
  @Trace error: string = '';
  @Trace busy: boolean = false;
  private directory: string = '';
  private prefs: preferences.Preferences | undefined = undefined;
  private applied: boolean = false;

  @Computed
  get displayName(): string { return this.appName || DEFAULT_APP_NAME; }
  @Computed
  get hasBackground(): boolean { return this.backgroundImage.length > 0; }
  @Computed
  get hasReaderBackground(): boolean { return this.readerBackgroundImage.length > 0; }
  @Computed
  get hasCustomIcon(): boolean { return this.appIcon.length > 0; }

  async initialize(context: common.Context): Promise<void> {
    if (this.applied) { return; }
    try {
      this.directory = `${context.filesDir}/theme`;
      if (!fs.accessSync(this.directory)) { await fs.mkdir(this.directory); }
      this.prefs = await preferences.getPreferences(context, { name: 'theme_studio_v1' });
      const raw = String(await this.prefs.get('state', ''));
      if (raw) {
        const state = restoreThemeStudioState(raw, this.directory);
        this.backgroundImage = this.existing(state.backgroundImage);
        this.backgroundOpacity = state.backgroundOpacity;
        this.readerBackgroundImage = this.existing(state.readerBackgroundImage);
        this.readerBackgroundOpacity = state.readerBackgroundOpacity;
        this.appName = state.appName;
        this.appIcon = this.existing(state.appIcon);
      }
      this.applied = true;
    } catch (_) { this.error = '个性设置暂时无法读取，已使用默认外观'; }
  }

  private existing(uri: string): string {
    return uri && fs.accessSync(uri.slice(7)) ? uri : '';
  }

  private async persist(): Promise<void> {
    if (!this.prefs) { throw new Error('个性设置正在加载，请稍后重试'); }
    const state: ThemeStudioState = {
      version: 2, backgroundImage: this.backgroundImage, backgroundOpacity: this.backgroundOpacity,
      readerBackgroundImage: this.readerBackgroundImage, readerBackgroundOpacity: this.readerBackgroundOpacity,
      appName: this.appName, appIcon: this.appIcon
    };
    try { await this.prefs.put('state', serializeThemeStudioState(state)); await this.prefs.flush(); }
    catch (_) { throw new Error('个性设置暂时无法保存，请检查剩余空间'); }
  }

  private async replaceAsset(kind: 'background' | 'icon' | 'readerBackground', uri: string): Promise<string> {
    if (!this.directory) { throw new Error('个性设置正在加载，请稍后重试'); }
    const icon = kind === 'icon';
    const prefix = kind === 'readerBackground' ? 'reader-background' : kind;
    const bytes = await ImageAssets.normalize(uri, icon ? 512 : 2048, icon ? 'image/png' : 'image/jpeg', icon ? 100 : 88);
    const path = `${this.directory}/${prefix}-${Date.now()}-${Math.random().toString(36).slice(2, 8)}.${icon ? 'png' : 'jpg'}`;
    try { await LocalFiles.write(path, bytes); }
    catch (_) { throw new Error('图片保存失败，请检查剩余空间后重试'); }
    return `file://${path}`;
  }

  private async removeFile(uri: string): Promise<void> {
    if (!uri) { return; }
    const path = uri.slice(7);
    try { if (fs.accessSync(path)) { await fs.unlink(path); } } catch (_) { /* Orphan files are harmless. */ }
  }

  async setBackgroundFromUri(uri: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true; this.error = '';
    try {
      const next = await this.replaceAsset('background', uri);
      const previous = this.backgroundImage;
      this.backgroundImage = next;
      try { await this.persist(); }
      catch (error) { this.backgroundImage = previous; await this.removeFile(next); throw (error as Error); }
      await this.removeFile(previous);
    } finally { this.busy = false; }
  }

  async clearBackground(): Promise<void> {
    const previous = this.backgroundImage;
    this.backgroundImage = '';
    try { await this.persist(); }
    catch (error) { this.backgroundImage = previous; throw (error as Error); }
    await this.removeFile(previous);
  }

  /** Live drag preview without writing preferences on every tick. */
  previewBackgroundOpacity(value: number): void {
    this.backgroundOpacity = clampBackgroundOpacity(value);
  }

  async setBackgroundOpacity(value: number): Promise<void> {
    const next = clampBackgroundOpacity(value);
    const previous = this.backgroundOpacity;
    this.backgroundOpacity = next;
    try { await this.persist(); }
    catch (error) { this.backgroundOpacity = previous; throw (error as Error); }
  }

  async setReaderBackgroundFromUri(uri: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true; this.error = '';
    try {
      const next = await this.replaceAsset('readerBackground', uri);
      const previous = this.readerBackgroundImage;
      this.readerBackgroundImage = next;
      try { await this.persist(); }
      catch (error) { this.readerBackgroundImage = previous; await this.removeFile(next); throw (error as Error); }
      await this.removeFile(previous);
    } finally { this.busy = false; }
  }

  async clearReaderBackground(): Promise<void> {
    const previous = this.readerBackgroundImage;
    this.readerBackgroundImage = '';
    try { await this.persist(); }
    catch (error) { this.readerBackgroundImage = previous; throw (error as Error); }
    await this.removeFile(previous);
  }

  /** Live drag preview for the reading page without persisting on every tick. */
  previewReaderBackgroundOpacity(value: number): void {
    this.readerBackgroundOpacity = clampReaderBackgroundOpacity(value);
  }

  async setReaderBackgroundOpacity(value: number): Promise<void> {
    const next = clampReaderBackgroundOpacity(value);
    const previous = this.readerBackgroundOpacity;
    this.readerBackgroundOpacity = next;
    try { await this.persist(); }
    catch (error) { this.readerBackgroundOpacity = previous; throw (error as Error); }
  }

  async setAppName(name: string): Promise<void> {
    const previous = this.appName;
    this.appName = normalizeAppName(name);
    try { await this.persist(); }
    catch (error) { this.appName = previous; throw (error as Error); }
  }

  async setAppIconFromUri(uri: string): Promise<void> {
    if (this.busy) { return; }
    this.busy = true; this.error = '';
    try {
      const next = await this.replaceAsset('icon', uri);
      const previous = this.appIcon;
      this.appIcon = next;
      try { await this.persist(); }
      catch (error) { this.appIcon = previous; await this.removeFile(next); throw (error as Error); }
      await this.removeFile(previous);
    } finally { this.busy = false; }
  }

  async clearAppIcon(): Promise<void> {
    const previous = this.appIcon;
    this.appIcon = '';
    try { await this.persist(); }
    catch (error) { this.appIcon = previous; throw (error as Error); }
    await this.removeFile(previous);
  }

  async resetAll(): Promise<void> {
    const bg = this.backgroundImage;
    const readerBg = this.readerBackgroundImage;
    const icon = this.appIcon;
    this.backgroundImage = ''; this.appIcon = ''; this.appName = '';
    this.backgroundOpacity = BACKGROUND_OPACITY_DEFAULT;
    this.readerBackgroundImage = ''; this.readerBackgroundOpacity = READER_BACKGROUND_OPACITY_DEFAULT;
    await this.persist();
    await this.removeFile(bg); await this.removeFile(readerBg); await this.removeFile(icon);
  }
}
