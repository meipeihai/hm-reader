import { ReaderMode } from '../../core/library/ReaderMode';
import { Palette, Size, Type } from '../../core/theme/Tokens';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { ReaderViewModel } from './ReaderViewModel';

/**
 * DuskGlow auto-reading control: hands-free page advance with three speed presets.
 * Owns its own timer so it is cancelled automatically when the reader chrome disappears.
 */
@ComponentV2
export struct ReaderAutoReadControl {
  @Param vm: ReaderViewModel = new ReaderViewModel();
  @Param scroller: ListScroller = new ListScroller();
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Param active: boolean = true;
  @Param scrollStep: number = 320;
  @Local autoReading: boolean = false;
  @Local autoSpeed: number = 2;
  private timer: number = -1;
  private internalAdvance: boolean = false;
  private advanceClearTimer: number = -1;

  aboutToDisappear(): void {
    this.stop();
    if (this.advanceClearTimer !== -1) { clearTimeout(this.advanceClearTimer); this.advanceClearTimer = -1; }
  }

  /** A page change not caused by the auto timer is a manual turn: hand control back to the reader. */
  @Monitor('vm.pageNumber')
  manualTurnDetected(): void {
    if (this.autoReading && !this.internalAdvance) { this.stop(); }
  }

  @Monitor('active')
  activeChanged(): void {
    if (!this.active) { this.stop(); }
  }

  private intervalMs(): number {
    const steps = [5200, 3800, 2600, 1800, 1100];
    return steps[Math.max(0, Math.min(steps.length - 1, this.autoSpeed - 1))];
  }

  private stop(): void {
    this.autoReading = false;
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private toggle(): void {
    if (this.autoReading) { this.stop(); return; }
    this.autoReading = true;
    this.timer = -1;
    this.schedule();
    this.getUIContext().getPromptAction().showToast({ message: '已开启自动阅读，点击按钮可暂停' });
  }

  private schedule(): void {
    if (!this.autoReading || !this.active) { this.stop(); return; }
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.advance();
    }, this.intervalMs());
  }

  private advance(): void {
    if (!this.autoReading || !this.active || this.vm.loading || this.vm.error ||
      this.vm.percentage >= 99) {
      this.stop();
      return;
    }
    const pace = 0.5 + this.autoSpeed * 0.2;
    if (this.vm.turnMode === ReaderMode.Scroll) {
      const base = this.scroller.currentOffset().yOffset;
      this.scroller.scrollTo({ xOffset: 0, yOffset: base + Math.round(this.scrollStep * pace), animation: true });
    } else {
      const total = Math.max(1000, this.vm.book?.characterCount ?? 100000);
      // Average characters per laid-out page, so a page turn follows real pagination.
      const perPage = Math.max(220, Math.round(total / Math.max(1, this.vm.pageCount)));
      this.internalAdvance = true;
      this.vm.seek(Math.min(total, this.vm.readOffset + Math.round(perPage * pace)), false);
      if (this.advanceClearTimer !== -1) { clearTimeout(this.advanceClearTimer); }
      this.advanceClearTimer = setTimeout(() => {
        this.internalAdvance = false;
        this.advanceClearTimer = -1;
      }, 600);
    }
    this.schedule();
  }

  private cycleSpeed(): void {
    this.autoSpeed = this.autoSpeed >= 5 ? 1 : this.autoSpeed + 1;
    this.getUIContext().getPromptAction().showToast({ message: `自动阅读速度：${this.autoSpeed}x` });
  }

  build() {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph(this.autoReading ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill')).fontSize(20)
          .fontColor([this.autoReading ? Palette.accent : Palette.textPrimary])
      }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
        .accessibilityText(this.autoReading ? '暂停自动阅读' : '开启自动阅读').id('readerAutoRead')
        .onClick(() => this.toggle())

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Text(`${this.autoSpeed}x`).fontSize(Type.caption).fontWeight(FontWeight.Bold)
          .fontColor(Palette.accent)
      }.width(Size.iconButton).height(Size.iconButton).backgroundColor(Color.Transparent)
        .accessibilityText('切换自动阅读速度').id('readerAutoSpeed')
        .onClick(() => this.cycleSpeed())
    }
  }
}
