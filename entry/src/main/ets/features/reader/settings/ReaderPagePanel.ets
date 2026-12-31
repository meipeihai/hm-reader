import { ReaderLayoutField } from '../../../core/library/ReaderLayout';
import { ReaderTypography } from '../../../core/theme/ReaderTokens';
import { ReaderLayoutLimits } from '../../../core/theme/ReaderTokens';
import { Palette, Radius, SheetMetrics, Size, Spacing, Type } from '../../../core/theme/Tokens';
import { Paper } from '../../../core/theme/PaperInk';
import { ReaderLayoutControl } from '../ReaderLayoutControl';
import { ReaderPreset, ReaderPresets } from '../ReaderPresets';
import { ReaderSession } from '../ReaderSession';
import { PaperCapsule, PaperCardTitle, PaperRow, PaperToggle } from './PaperWidgets';
import { ReaderSettingsCard } from './ReaderSettingsCard';
import { ReaderTemplatePanel } from './ReaderTemplatePanel';
import { AppearanceStore, FixedLayoutTone } from '../../../core/theme/AppearanceStore';

/** Page tab: soft one-tap presets, grouped margins, status bar and reset. */
@ComponentV2
export struct ReaderPagePanel {
  @Param vm: ReaderSession = new ReaderSession();
  @Param appearance: AppearanceStore = AppearanceStore.shared;
  private static readonly tones: FixedLayoutTone[] = ['auto', 'original', 'soft', 'night'];

  private toneLabel(tone: FixedLayoutTone): string {
    if (tone === 'original') { return '原色'; }
    if (tone === 'soft') { return '柔和'; }
    if (tone === 'night') { return '夜间'; }
    return '跟随主题';
  }

  /** Margin steps snap to half a text line so a change always shifts a whole line. */
  private lineStep(): number {
    return Math.max(2, Math.round(ReaderTypography.lineHeight(this.vm.fontSize, this.vm.layout.lineHeight) / 2));
  }

  private presetActive(preset: ReaderPreset): boolean {
    return Math.abs(this.vm.fontSize - preset.fontSize) < 0.05 &&
      Math.abs(this.vm.layout.lineHeight - preset.lineHeight) < 0.051 &&
      Math.abs(this.vm.layout.paragraphGap - preset.paragraphGap) < 0.5 &&
      Math.abs(this.vm.layout.paragraphIndent - preset.paragraphIndent) < 0.5 &&
      (this.vm.layout.textJustify > 0) === (preset.textJustify > 0) &&
      Math.abs(this.vm.layout.horizontalMargin - preset.horizontalMargin) < 0.5 &&
      Math.abs(this.vm.layout.fontWeight - preset.fontWeight) < 1;
  }

  @Builder
  sectionMark(title: string) {
    Row({ space: 6 }) {
      Row().width(3).height(12).borderRadius(2).backgroundColor(Paper.gold).opacity(0.75)
      Text(title).fontSize(Type.label).fontWeight(FontWeight.Medium).fontColor(Paper.inkSoft)
    }.alignItems(VerticalAlign.Center).padding({ left: Spacing.xs, right: Spacing.xs })
  }

  build() {
    Column({ space: Spacing.sm }) {
      this.sectionMark('一键排版')
      Row({ space: Spacing.sm }) {
        ForEach(ReaderPresets.all, (preset: ReaderPreset) => {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Column({ space: 3 }) {
              Row({ space: 2 }) {
                Text(preset.label).fontSize(Type.body).fontWeight(FontWeight.Medium)
                  .fontColor(this.presetActive(preset) ? Paper.gold : Paper.ink)
                if (this.presetActive(preset)) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(13).fontColor([Paper.gold])
                }
              }.alignItems(VerticalAlign.Center)
              Text(preset.description).fontSize(Type.caption).maxLines(2).textAlign(TextAlign.Center)
                .lineHeight(16).fontColor(Paper.inkSoft)
            }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          }
          .layoutWeight(1).height(76).padding(0).borderRadius(Radius.card - 6)
          .backgroundColor(this.presetActive(preset) ? Paper.goldSoft : Paper.card)
          .border({ width: 1, color: this.presetActive(preset) ? Paper.gold : Paper.hairline,
            radius: Radius.card - 6 })
          .onClick(() => { void ReaderPresets.apply(this.vm, preset); })
        }, (preset: ReaderPreset) => `${preset.id}:${this.vm.fontSize}:${this.vm.layoutRevision}`)
      }.width('100%')

      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperCardTitle({ title: '页面' })
        ReaderLayoutControl({ label: '左右边距', value: this.vm.layout.horizontalMargin,
          maximum: ReaderLayoutLimits.maxHorizontalMargin, step: ReaderLayoutLimits.marginStep,
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.HorizontalMargin, value); } })
        ReaderLayoutControl({ label: '上边距', value: this.vm.layout.topMargin,
          maximum: ReaderLayoutLimits.maxVerticalMargin, step: ReaderLayoutLimits.marginStep,
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.TopMargin, value); } })
        ReaderLayoutControl({ label: '下边距', value: this.vm.layout.bottomMargin,
          maximum: ReaderLayoutLimits.maxVerticalMargin, step: this.lineStep(),
          onChange: (value: number) => { void this.vm.setLayout(ReaderLayoutField.BottomMargin, value); } })
      }

      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperRow({ label: '状态栏和导航栏', rule: false }) {
          PaperToggle({ checked: this.vm.layout.showInfoBar > 0,
            onChange: (on: boolean) => { void this.vm.setLayout(ReaderLayoutField.ShowInfoBar, on ? 1 : 0); } })
        }
      }

      ReaderTemplatePanel({ vm: this.vm })
      Button('恢复本书默认排版', { type: ButtonType.Normal, stateEffect: true })
        .buttonStyle(ButtonStyleMode.NORMAL)
        .fontColor(Palette.textPrimary)
        .width('100%').height(Size.minimumTouch + 4).borderRadius(Radius.pill)
        .backgroundColor(Palette.surfaceAlt)
        .onClick(() => { this.vm.resetLayout(); })
      Text('排版按书籍单独保存；未手动调整时按窗口与书籍图片占比自动适配边距；下边距按半行递进。')
        .fontSize(Type.caption).fontColor(Paper.inkSoft).width('100%')
        .padding({ left: Spacing.sm, right: Spacing.sm })
      this.sectionMark('固定版式色调（仅固定版式书籍生效）')
      ReaderSettingsCard({ radius: Radius.card - 4 }) {
        PaperRow({ label: '色调', rule: false }) {
          PaperCapsule({ compact: true,
            options: ReaderPagePanel.tones.map((tone: FixedLayoutTone) => this.toneLabel(tone)),
            selected: ReaderPagePanel.tones.indexOf(this.appearance.fixedLayoutTone),
            onSelect: (index: number) => { void this.appearance.setFixedLayoutTone(ReaderPagePanel.tones[index]); } })
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: SheetMetrics.inset, right: SheetMetrics.inset, top: Spacing.sm, bottom: Spacing.sm })
  }
}
