import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { LegalStore } from '../core/legal/LegalStore';
import { FontStore } from '../core/fonts/FontStore';
import { LibraryStore } from '../core/library/LibraryStore';
import { ReadingStore } from '../core/reading/ReadingStore';
import { WelcomeLetterStore } from '../core/help/WelcomeLetterStore';
import { AppInfo } from './AppInfo';

@ObservedV2
export class AppStartup {
  static readonly shared: AppStartup = new AppStartup();
  @Trace ready: boolean = false;
  @Trace busy: boolean = false;
  @Trace error: string = '';
  private context: common.UIAbilityContext | undefined = undefined;
  private ui: UIContext | undefined = undefined;
  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    await LegalStore.shared.initialize(context);
    if (LegalStore.shared.accepted) { await this.start(); }
  }
  attachUI(ui: UIContext): void {
    this.ui = ui;
    if (this.ready) { FontStore.shared.attachUI(ui); }
  }
  async start(): Promise<void> {
    if (!LegalStore.shared.accepted || !this.context || this.ready || this.busy) { return; }
    this.busy = true; this.error = '';
    try {
      // Independent stores load concurrently so a large library does not delay fonts or the ledger.
      await Promise.all([
        FontStore.shared.initialize(this.context),
        LibraryStore.shared.initialize(this.context),
        ReadingStore.shared.initialize(this.context),
        WelcomeLetterStore.shared.initialize(this.context, AppInfo.versionName)
      ]);
      if (this.ui) { FontStore.shared.attachUI(this.ui); }
      this.ready = true;
    } catch (_) { this.error = '书库初始化未完成，请重试'; }
    finally { this.busy = false; }
  }
}
