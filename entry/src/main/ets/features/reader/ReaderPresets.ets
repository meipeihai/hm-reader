import { ReaderLayoutField } from '../../core/library/ReaderLayout';
import { ReaderSession } from './ReaderSession';

export class ReaderPreset {
  readonly id: string;
  readonly label: string;
  readonly description: string;
  readonly fontSize: number;
  readonly lineHeight: number;
  readonly paragraphGap: number;
  readonly paragraphIndent: number;
  readonly textJustify: number;
  readonly horizontalMargin: number;
  readonly fontWeight: number;
  constructor(id: string, label: string, description: string, fontSize: number, lineHeight: number,
    paragraphGap: number, paragraphIndent: number, textJustify: number, horizontalMargin: number,
    fontWeight: number = 400) {
    this.id = id; this.label = label; this.description = description; this.fontSize = fontSize;
    this.lineHeight = lineHeight; this.paragraphGap = paragraphGap; this.paragraphIndent = paragraphIndent;
    this.textJustify = textJustify; this.horizontalMargin = horizontalMargin; this.fontWeight = fontWeight;
  }
}

/** Curated book-like typography presets exposed at the top of the layout panel. */
export class ReaderPresets {
  static readonly all: ReaderPreset[] = [
    new ReaderPreset('paper', '纸书', '2 字缩进 · 两端对齐', 20, 1.8, 12, 2, 1, 20),
    new ReaderPreset('immersive', '沉浸', '大字号 · 宽松行距', 22, 1.95, 16, 2, 1, 24),
    new ReaderPreset('compact', '紧凑', '单屏更多字 · 轻盈段距', 18, 1.65, 8, 2, 1, 18)
  ];

  static async apply(vm: ReaderSession, preset: ReaderPreset): Promise<void> {
    await vm.setFontSize(preset.fontSize);
    await vm.setLayout(ReaderLayoutField.LineHeight, preset.lineHeight);
    await vm.setLayout(ReaderLayoutField.ParagraphGap, preset.paragraphGap);
    await vm.setLayout(ReaderLayoutField.ParagraphIndent, preset.paragraphIndent);
    await vm.setLayout(ReaderLayoutField.TextJustify, preset.textJustify);
    await vm.setLayout(ReaderLayoutField.HorizontalMargin, preset.horizontalMargin);
    await vm.setLayout(ReaderLayoutField.FontWeight, preset.fontWeight);
  }
}
