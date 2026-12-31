import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ReaderSpeech } from './ReaderSpeech';
import { DEFAULT_NOTE_COLOR, NOTE_COLOR_PRESETS, NoteColorOption, ReadingNoteType } from '../../core/reading/ReadingNoteModels';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { DictionaryEntry, OfflineDictionary } from '../../core/library/OfflineDictionary';

/** Floating actions for the current text selection: highlight, underline or attach a thought. */
@ComponentV2
export struct ReaderSelectionBar {
  @Param bookId: string = '';
  @Param bookTitle: string = '';
  @Param chapter: string = '';
  @Param start: number = 0;
  @Param end: number = 0;
  @Param excerpt: string = '';
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Local noteStore: ReadingNoteStore = ReadingNoteStore.shared;
  @Local color: string = DEFAULT_NOTE_COLOR;
  @Local thought: string = '';
  @Local saving: boolean = false;
  @Local lookupTerm: string = '';
  @Local lookupEntries: DictionaryEntry[] = [];
  @Event onDismiss: () => void = () => {};

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context && !this.noteStore.ready) { void this.noteStore.initialize(context); }
  }

  private copyExcerpt(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.excerpt);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '已复制选中文字' });
    }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败，请重试' });
    });
    this.onDismiss();
  }

  private speakExcerpt(): void {
    if (this.end <= this.start) { return; }
    ReaderSpeech.playFrom(this.start);
    this.onDismiss();
  }

  private lookup(): void {
    const text = this.excerpt.trim().replace(/[，。、；：！？\s]+/g, ' ').split(' ')[0] ?? '';
    this.lookupTerm = text.slice(0, 12);
    this.lookupEntries = OfflineDictionary.lookup(this.lookupTerm);
  }

  private async save(type: ReadingNoteType): Promise<void> {
    if (this.saving || !this.bookId || this.end <= this.start) { return; }
    this.saving = true;
    try {
      await this.noteStore.addNote(this.bookId, this.bookTitle, this.chapter, this.excerpt, this.thought,
        type, this.color, this.start, this.end);
      const label = type === 'underline' ? '已添加下划线' : type === 'note' ? '已保存想法' : '已高亮选中文字';
      this.getUIContext().getPromptAction().showToast({ message: label });
      this.thought = '';
      this.onDismiss();
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: (error as Error).message || '保存失败，请重试' });
    } finally {
      this.saving = false;
    }
  }

  @Builder
  colorDot(option: NoteColorOption) {
    Button({ type: ButtonType.Circle }) {
      if (this.color === option.hex) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(12).fontColor(['#FFFFFF'])
      }
    }.width(24).height(24).backgroundColor(option.hex).accessibilityText(option.label)
      .responseRegion({ x: -10, y: -10, width: Size.minimumTouch, height: Size.minimumTouch })
      .onClick(() => { this.color = option.hex; })
  }

  build() {
    Column({ space: Spacing.sm }) {
      Row({ space: Spacing.sm }) {
        Text(this.excerpt.length > 26 ? `${this.excerpt.slice(0, 26)}…` : this.excerpt)
          .fontSize(Type.caption).fontColor(this.palette.secondaryText).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        ForEach(NOTE_COLOR_PRESETS, (option: NoteColorOption) => {
          this.colorDot(option)
        }, (option: NoteColorOption) => option.id)
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: Spacing.sm }) {
        Button('高亮').fontSize(Type.label).height(34).fontColor(this.palette.onAccent)
          .backgroundColor(this.palette.accent).enabled(!this.saving)
          .onClick(() => { void this.save('highlight'); })
        Button('下划线').fontSize(Type.label).height(34).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).enabled(!this.saving)
          .onClick(() => { void this.save('underline'); })
        Button('复制').fontSize(Type.label).height(34).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).onClick(() => this.copyExcerpt())
        Button('朗读').fontSize(Type.label).height(34).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).onClick(() => this.speakExcerpt())
        Button('查词').fontSize(Type.label).height(34).fontColor(this.palette.text)
          .backgroundColor(this.palette.controlFill).onClick(() => this.lookup())
        TextInput({ text: this.thought, placeholder: '写点想法' }).layoutWeight(1).height(34)
          .fontSize(Type.caption).fontColor(this.palette.text).backgroundColor(this.palette.controlFill)
          .borderRadius(Radius.pill).onChange((value: string) => { this.thought = value; })
        Button('保存').fontSize(Type.label).height(34).fontColor(this.palette.accent)
          .backgroundColor(this.palette.controlFill).enabled(!this.saving)
          .onClick(() => { void this.save('note'); })
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.lookupTerm.length > 0) {
        Column({ space: 4 }) {
          Row() {
            Text(`「${this.lookupTerm}」离线释义`).fontSize(Type.caption).fontColor(this.palette.secondaryText)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('关闭').fontSize(Type.caption).fontColor(this.palette.accent)
              .onClick(() => { this.lookupTerm = ''; this.lookupEntries = []; })
          }.width('100%')
          if (this.lookupEntries.length === 0) {
            Text('本地词典未收录该词，可改用更短的词语再查。').fontSize(Type.caption).fontColor(this.palette.text)
              .width('100%')
          }
          ForEach(this.lookupEntries, (entry: DictionaryEntry) => {
            Text(`${entry.term}${entry.reading ? `（${entry.reading}）` : ''}：${entry.definition}`)
              .fontSize(Type.caption).fontColor(this.palette.text).width('100%').maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }, (entry: DictionaryEntry) => entry.term)
        }.width('100%').padding({ top: Spacing.xs }).alignItems(HorizontalAlign.Start)
      }
    }.width('100%').padding({ left: Spacing.md, right: Spacing.md, top: Spacing.sm, bottom: Spacing.sm })
      .backgroundColor(this.palette.surface).borderRadius(Radius.card)
      .border({ width: 0.5, color: this.palette.border })
  }
}
