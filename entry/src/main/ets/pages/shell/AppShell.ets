import { common } from '@kit.AbilityKit';
import { PrivacyLockStore } from '../../core/privacy/PrivacyLockStore';
import { ReplaceRulesStore } from '../../core/content/ReplaceRulesStore';
import { WelcomeLetterStore } from '../../core/help/WelcomeLetterStore';
import { FolderScanService } from '../../core/library/FolderScanService';
import { LibraryStore } from '../../core/library/LibraryStore';
import { ShelfGroupStore } from '../../core/library/ShelfGroupStore';
import { ReadingGoalStore } from '../../core/reading/ReadingGoalStore';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { AppRouter } from '../../core/router/AppRouter';
import { ResponsiveLayout } from '../../core/theme/ResponsiveLayout';
import { Palette } from '../../core/theme/Tokens';
import { ThemeStudioStore } from '../../core/theme/ThemeStudioStore';
import { WelcomeTransition } from '../../core/widgets/WelcomeTransition';
import { PrivacyLockOverlay } from '../../features/privacy/PrivacyLockOverlay';
import { dispatchAppRoute } from './routes/RouteDispatcher';
import { ShellTabs } from './ShellTabs';

/** Root Navigation container hosting tabs, global routes and the first-launch welcome transition. */
@ComponentV2
export struct AppShell {
  @Local private welcome: WelcomeLetterStore = WelcomeLetterStore.shared;
  @Local private showWelcome: boolean = false;
  @Local private studio: ThemeStudioStore = ThemeStudioStore.shared;
  @Local private privacy: PrivacyLockStore = PrivacyLockStore.shared;
  @Local private windowWidth: number = 0;
  @Local private windowHeight: number = 0;

  private ensureOptionalStores(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      if (!ReplaceRulesStore.shared.ready) {
        void ReplaceRulesStore.shared.initialize(context);
      }
      if (!ReadingNoteStore.shared.ready) {
        void ReadingNoteStore.shared.initialize(context);
      }
      if (!ReadingGoalStore.shared.ready) {
        void ReadingGoalStore.shared.initialize(context);
      }
      void ShelfGroupStore.shared.load(context);
      void FolderScanService.shared.load(context);
      void PrivacyLockStore.shared.initialize(context);
    }
  }

  @Builder
  private destinationBuilder(name: string, param: Object) {
    dispatchAppRoute(name, param, this.windowWidth)
  }

  build() {
    Navigation(AppRouter.stack) {
      Stack({ alignContent: Alignment.TopStart }) {
        ShellTabs({
          windowWidth: this.windowWidth,
          windowHeight: this.windowHeight,
          onReady: () => this.ensureOptionalStores()
        })
        if (this.privacy.locked) { PrivacyLockOverlay() }
        if (this.showWelcome) {
          WelcomeTransition({ displayName: this.studio.displayName, onFinished: () => {
            this.showWelcome = false;
            this.welcome.markSeen();
          } })
        }
      }
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .navDestination(this.destinationBuilder)
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .backgroundColor(Palette.bg)
    .width('100%')
    .height('100%')
    .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
      const w = Number(size.width);
      const h = Number(size.height);
      this.windowWidth = w;
      this.windowHeight = h;
      ResponsiveLayout.updateWindow(w, h);
      if (this.welcome.pending && !this.showWelcome && w > 0) {
        this.showWelcome = true;
      }
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
