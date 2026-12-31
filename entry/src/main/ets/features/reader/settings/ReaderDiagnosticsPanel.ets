import { FontStore } from '../../../core/fonts/FontStore';
import { ReaderMode } from '../../../core/library/ReaderMode';
import { AppearanceStore } from '../../../core/theme/AppearanceStore';
import { Palette, Radius, ReaderTypography, SheetMetrics, Size, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderDiagExportResult, ReaderDiagService } from '../ReaderDiagService';
import { ReaderDiagGeometry, ReaderDiagState } from '../ReaderDiagState';
import { ReaderPageAudit } from '../ReaderPageAudit';
import { ReaderPageSetup, ReaderPageSetupResult } from '../ReaderPageSetup';
import { ReaderSession } from '../ReaderSession';
import { ReaderViewModel } from '../ReaderViewModel';
import { ReaderSettingsCard } from './ReaderSettingsCard';

/** Diagnostics tab: export the layout snapshot, or audit how well pages fill the box. */
@ComponentV2
export struct ReaderDiagnosticsPanel {
  @Param vm: ReaderSession = new ReaderSession();
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  @Param fonts: FontStore = FontStore.shared;
  @Local busy: boolean = false;
  @Local message: string = '';
  @Local output: string = '';

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  private async exportText(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      const result: ReaderDiagExportResult = await ReaderDiagService.exportReport(
        this.getUIContext(), this.vm, this.appearance, this.fonts);
      this.message = result.message;
      this.output = result.text;
    } catch (error) {
      this.message = (error as Error).message || '导出诊断信息失败，请重试';
    } finally {
      this.busy = false;
    }
  }

  /** Rebuilds the paginator with the live geometry, or explains why auditing is unavailable. */
  private buildAudit(): ReaderPageSetupResult | undefined {
    const geometry: ReaderDiagGeometry | undefined = ReaderDiagState.geometry();
    const view = this.vm as ReaderViewModel;
    if (this.vm.turnMode === ReaderMode.Scroll) {
      this.message = '滚动模式不分页；请切到左右翻页或双页模式后再运行分页自检。';
      return undefined;
    }
    if (view.fixedLayout()) {
      this.message = '固定版式按原书分页，不参与重排自检。';
      return undefined;
    }
    if (!geometry || !this.vm.document) {
      this.message = '还没有可用的排版现场：请返回阅读页停留一页后再运行自检。';
      return undefined;
    }
    return ReaderPageSetup.create({ ui: this.getUIContext(), vm: this.vm, bookId: view.book?.id ?? '',
      fontFamily: ReaderDiagService.activeFontFamily(this.vm, this.appearance, this.fonts),
      width: geometry.pageWidth, viewportHeight: geometry.viewportHeight, mode: geometry.mode });
  }

  private async auditChapter(): Promise<void> {
    if (this.busy) { return; }
    const setup = this.buildAudit();
    if (!setup) { return; }
    this.busy = true;
    this.message = '正在检查当前章节的分页…';
    try {
      const leaf = await setup.paginator.locate(this.vm.readOffset);
      const leaves = setup.paginator.cachedChapter(leaf.chapterIndex) ?? [];
      const line = ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight);
      const summary = ReaderPageAudit.inspect(leaves, setup.budget, line, this.vm.layout.paragraphGap);
      const title = `第 ${leaf.chapterIndex + 1} 章 · ${this.vm.chapterTitle}`;
      this.output = ReaderPageAudit.format(summary, title, setup.budget, line).join('\n');
      this.message = `本章共 ${summary.pageCount} 页，底部留白超限 ${summary.flagged} 页。`;
    } catch (error) {
      this.message = (error as Error).message || '分页自检失败，请重试';
    } finally {
      setup.paginator.dispose();
      this.busy = false;
    }
  }

  private async auditBook(): Promise<void> {
    if (this.busy) { return; }
    const setup = this.buildAudit();
    if (!setup) { return; }
    this.busy = true;
    this.message = '正在检查整本书（最多前 12 章）…';
    const lines: string[] = [];
    try {
      const document = this.vm.document!;
      const chapterCount = Math.min(document.chapters.length, 12);
      const line = ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight);
      const round = (value: number): number => Math.round(value * 10) / 10;
      let pages = 0;
      let flagged = 0;
      let blocked = 0;
      let checked = 0;
      let truncated = false;
      for (let index = 0; index < chapterCount; index++) {
        const chapter = document.chapters[index];
        const first = document.paragraphs[chapter.paragraphIndex];
        if (!first) { continue; }
        const leaf = await setup.paginator.locate(first.offset);
        if (leaf.chapterIndex !== index) { continue; }
        const leaves = setup.paginator.cachedChapter(index) ?? [];
        const summary = ReaderPageAudit.inspect(leaves, setup.budget, line, this.vm.layout.paragraphGap);
        checked++;
        pages += summary.pageCount;
        flagged += summary.flagged;
        blocked += summary.blocked;
        if (summary.flagged > 0) {
          lines.push(...ReaderPageAudit.format(summary, `第 ${index + 1} 章 · ${chapter.title}`,
            setup.budget, line, false));
        }
        if (pages >= 600) { truncated = true; break; }
      }
      const head = `已检查 ${checked} 章 · ${pages} 页${truncated ? '（达到 600 页上限，提前结束）' : ''} · ` +
        `页高 ${round(setup.budget)}vp · 行高 ${round(line)}vp`;
      const verdict = flagged === 0 ? '未发现底部留白超过 1.15 行的页面。' :
        `底部留白超过 1.15 行：${flagged} 页，其中 ${blocked} 页的下一块为表格/图片/分隔线/封面。`;
      this.output = [head, verdict, ...lines].join('\n');
      this.message = `整本自检完成：${checked} 章，${flagged} 页留白超限。`;
    } catch (error) {
      this.message = (error as Error).message || '整本自检失败，请重试';
    } finally {
      setup.paginator.dispose();
      this.busy = false;
    }
  }

  build() {
    Column({ space: Spacing.sm }) {
      this.sectionMark('排版诊断')
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        Column({ space: Spacing.sm }) {
          Button('导出排版诊断').buttonStyle(ButtonStyleMode.NORMAL)
            .backgroundColor(Palette.accent).fontColor(Palette.onAccent)
            .width('100%').height(Size.minimumTouch).borderRadius(Radius.pill)
            .enabled(!this.busy).onClick(() => { void this.exportText(); })
          Row({ space: Spacing.sm }) {
            Button('自检本章分页').buttonStyle(ButtonStyleMode.NORMAL)
              .backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary)
              .layoutWeight(1).height(Size.minimumTouch).borderRadius(Radius.pill)
              .enabled(!this.busy).onClick(() => { void this.auditChapter(); })
            Button('自检前 12 章').buttonStyle(ButtonStyleMode.NORMAL)
              .backgroundColor(Palette.surfaceAlt).fontColor(Palette.textPrimary)
              .layoutWeight(1).height(Size.minimumTouch).borderRadius(Radius.pill)
              .enabled(!this.busy).onClick(() => { void this.auditBook(); })
          }.width('100%')
          if (this.busy) { LoadingProgress().width(Size.iconButton).height(Size.iconButton) }
        }.width('100%')
      }
      if (this.message.length > 0) {
        Text(this.message).fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%')
          .lineHeight(18).padding({ left: Spacing.sm, right: Spacing.sm })
          .copyOption(CopyOptions.LocalDevice)
      }
      if (this.output.length > 0) {
        Scroll() {
          Text(this.output).fontSize(Type.caption).fontColor(Paper.ink)
            .lineHeight(18).padding(Spacing.md).width('100%')
            .copyOption(CopyOptions.LocalDevice).textAlign(TextAlign.Start)
        }.width('100%').constraintSize({ maxHeight: 240 })
          .align(Alignment.TopStart).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
          .backgroundColor(Paper.cardAlt).borderRadius(Radius.card - 6)
      }
      Text('诊断只包含排版参数、最近一次校准记录和当前页的一小段锚点文字，不包含整本书内容。分页自检按排版测量值计算，原生渲染误差由页面自动校准处理。')
        .fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%')
        .lineHeight(18).padding({ left: Spacing.sm, right: Spacing.sm })
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
