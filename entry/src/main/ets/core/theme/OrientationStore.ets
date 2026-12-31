import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { window } from '@kit.ArkUI';

const PREF_NAME: string = 'app_orientation_v1';
const KEY_PORTRAIT: string = 'portraitLock';

/**
 * App-level portrait lock. Off follows the system rotation switch (staying portrait while the
 * system is rotation-locked); on pins the window to portrait whatever the system switch says.
 * The window reference arrives from EntryAbility once the main window exists.
 */
@ObservedV2
export class OrientationStore {
  private static instance: OrientationStore | undefined = undefined;
  static get shared(): OrientationStore {
    if (!OrientationStore.instance) { OrientationStore.instance = new OrientationStore(); }
    return OrientationStore.instance;
  }

  @Trace portraitLocked: boolean = false;
  @Trace ready: boolean = false;
  private prefs: preferences.Preferences | undefined = undefined;
  private win: window.Window | undefined = undefined;

  /** Called once from EntryAbility before the first page is loaded. */
  async initialize(context: common.Context, win?: window.Window): Promise<void> {
    this.win = win;
    if (this.ready) { this.apply(); return; }
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREF_NAME });
      this.portraitLocked = String(await this.prefs.get(KEY_PORTRAIT, '0')) === '1';
    } catch (_) {
      this.prefs = undefined;
      this.portraitLocked = false;
    }
    this.ready = true;
    this.apply();
  }

  /** Persists the switch and re-applies the window orientation; a failed write rolls back. */
  async setPortraitLocked(locked: boolean): Promise<void> {
    const previous: boolean = this.portraitLocked;
    this.portraitLocked = locked;
    this.apply();
    if (!this.prefs) { return; }
    try {
      await this.prefs.put(KEY_PORTRAIT, locked ? '1' : '0');
      await this.prefs.flush();
    } catch (_) {
      this.portraitLocked = previous;
      this.apply();
      throw new Error('竖屏锁定设置暂时无法保存，请稍后重试');
    }
  }

  /** Portrait when locked; otherwise auto rotation that still obeys the system rotation switch. */
  private apply(): void {
    if (!this.win) { return; }
    const orientation: window.Orientation = this.portraitLocked ?
      window.Orientation.PORTRAIT : window.Orientation.AUTO_ROTATION_RESTRICTED;
    try {
      this.win.setPreferredOrientation(orientation).catch((_error: Error) => { /* keep current orientation */ });
    } catch (_) { /* window not ready yet */ }
  }
}
