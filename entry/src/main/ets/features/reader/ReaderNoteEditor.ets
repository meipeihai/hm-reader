import { ReaderOverlay } from '../../core/theme/ReaderOverlay';
import { pasteboard } from '@kit.BasicServicesKit';
import { NOTE_COLOR_PRESETS, NoteColorOption, ReadingNote, ReadingNoteType } from '../../core/reading/ReadingNoteModels';
import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { ReaderPalette, ReaderThemes } from '../../core/theme/ReaderThemes';
import { Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { ReaderNoteEditorState } from './ReaderNoteEditorState';

/** Floating editor for an existing in-text annotation: recolor, retype, edit thought or delete. */
@ComponentV2
export struct ReaderNoteEditor {
  @Param palette: ReaderPalette = ReaderThemes.day;
  @Local state: ReaderNoteEditorState = ReaderNoteEditorState.shared;
  @Local store: ReadingNoteStore = ReadingNoteStore.shared;
  @Local draft: string = '';
  @Local type: ReadingNoteType = 'highlight';
  @Local color: string = '#F6D365';
  @Local saving: boolean = false;

  aboutToAppear(): void { this.load(); }

  @Monitor('state.noteId')
  noteChanged(): void { this.load(); }

  private activeNote(): ReadingNote | undefined {
    void this.store.revision;
    return ReaderNoteEditorState.findNote(this.store.notes, this.state.noteId);
  }

  private load(): void {
    const note = this.activeNote();
    if (!note) { return; }
    this.draft = note.note;
    this.type = note.type;
    this.color = note.color;
  }

  private async save(): Promise<void> {
    const note = this.activeNote();
    if (!note || this.saving) { return; }
    this.saving = true;
    try {
      await this.store.updateNote(note.id, this.draft, this.type, this.color);
      this.getUIContext().getPromptAction().showToast({ message: '已更新标注' });
      this.state.close();
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '更新失败，请重试' });
    } finally {
      this.saving = false;
    }
  }

  private async remove(): Promise<void> {
    const note = this.activeNote();
    if (!note || this.saving) { return; }
    this.saving = true;
    try {
      await this.store.removeNote(note.id);
      this.getUIContext().getPromptAction().showToast({ message: '已删除标注' });
      this.state.close();
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试' });
    } finally {
      this.saving = false;
    }
  }

  private copy(): void {
    const note = this.activeNote();
    if (!note) { return; }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, note.excerpt);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '已复制摘录' });
    }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败，请重试' });
    });
  }

  private typeLabel(kind: ReadingNoteType): string {
    return kind === 'underline' ? '下划线' : kind === 'note' ? '想法' : '高亮';
  }

  build() {
    if (this.state.noteId && this.activeNote()) {
      Stack({ alignContent: Alignment.Bottom }) {
        Row().width('100%').height('100%').backgroundColor(ReaderOverlay.scrim)
          .onClick(() => { this.state.close(); })
        Column({ space: Spacing.sm }) {
          Row({ space: Spacing.sm }) {
            Text(this.activeNote()?.excerpt ?? '').fontSize(Type.caption).fontColor(this.palette.secondaryText)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Button('复制').fontSize(Type.caption).height(30).fontColor(this.palette.text)
              .backgroundColor(this.palette.controlFill).onClick(() => this.copy())
            Button('删除').fontSize(Type.caption).height(30).fontColor(this.palette.accent)
              .backgroundColor(this.palette.controlFill).enabled(!this.saving).onClick(() => { void this.remove(); })
          }.width('100%').alignItems(VerticalAlign.Center)
          Row({ space: Spacing.xs }) {
            ForEach(['highlight', 'underline', 'note'] as ReadingNoteType[], (kind: ReadingNoteType) => {
              Text(this.typeLabel(kind)).fontSize(Type.caption)
                .fontWeight(this.type === kind ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.type === kind ? this.palette.onAccent : this.palette.secondaryText)
                .backgroundColor(this.type === kind ? this.palette.accent : this.palette.controlFill)
                .borderRadius(Radius.pill).padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .onClick(() => { this.type = kind; })
            }, (kind: ReadingNoteType) => kind)
            Blank()
            ForEach(NOTE_COLOR_PRESETS, (option: NoteColorOption) => {
              Button({ type: ButtonType.Circle }) {
                if (this.color === option.hex) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(10).fontColor(['#FFFFFF'])
                }
              }.width(22).height(22).backgroundColor(option.hex).accessibilityText(option.label)
                .responseRegion({ x: -11, y: -11, width: Size.minimumTouch, height: Size.minimumTouch })
                .onClick(() => { this.color = option.hex; })
            }, (option: NoteColorOption) => option.id)
          }.width('100%').alignItems(VerticalAlign.Center)
          Row({ space: Spacing.sm }) {
            TextInput({ text: this.draft, placeholder: '写点想法' }).layoutWeight(1).height(36)
              .fontSize(Type.caption).fontColor(this.palette.text).backgroundColor(this.palette.controlFill)
              .borderRadius(Radius.pill).onChange((value: string) => { this.draft = value; })
            Button('保存').fontSize(Type.label).height(36).fontColor(this.palette.onAccent)
              .backgroundColor(this.palette.accent).enabled(!this.saving).onClick(() => { void this.save(); })
          }.width('100%').alignItems(VerticalAlign.Center)
        }.width('100%').padding(Spacing.md).backgroundColor(this.palette.surface)
          .borderRadius({ topLeft: Radius.card, topRight: Radius.card })
          .border({ width: 0.5, color: this.palette.border })
          .margin({ bottom: 0 })
      }.width('100%').height('100%')
    }
  }
}
