import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'DuskGlowWelcome';
const SEEN_VERSION_KEY: string = 'seen_version';

export class WelcomeLetterCopy {
  static readonly sheetTitle: string = '欢迎使用';
  static readonly heading: string = '欢迎使用';
  static readonly paragraphs: string[] = [];
  static readonly signature: string = '';
  static readonly confirmLabel: string = '开始使用';
}

/** Tracks first-launch welcome transition visibility per version without blocking startup. */
@ObservedV2
export class WelcomeLetterStore {
  private static instance: WelcomeLetterStore | undefined = undefined;
  static get shared(): WelcomeLetterStore {
    if (!WelcomeLetterStore.instance) { WelcomeLetterStore.instance = new WelcomeLetterStore(); }
    return WelcomeLetterStore.instance;
  }

  @Trace pending: boolean = false;
  private prefs: preferences.Preferences | undefined = undefined;
  private version: string = '';
  private persistQueue: Promise<void> = Promise.resolve();

  async initialize(context: common.Context, version: string, name: string = 'welcome_letter_v1'): Promise<void> {
    this.version = version;
    try {
      this.prefs = await preferences.getPreferences(context, { name });
      const seen = String(await this.prefs.get(SEEN_VERSION_KEY, ''));
      this.pending = seen !== version;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'Welcome letter state unavailable: %{public}s', (error as Error).message);
      this.pending = false;
    }
  }

  markSeen(): Promise<void> {
    this.pending = false;
    const prefs = this.prefs;
    const version = this.version;
    if (!prefs || !version) { return Promise.resolve(); }
    const task = this.persistQueue.then(async () => {
      try {
        await prefs.put(SEEN_VERSION_KEY, version);
        await prefs.flush();
      } catch (error) {
        hilog.warn(0x0000, TAG, 'Failed to persist welcome letter state: %{public}s', (error as Error).message);
      }
    });
    this.persistQueue = task;
    return task;
  }
}
