import { ReadingNote, ReadingNoteType } from '../../core/reading/ReadingNoteModels';

/** Which annotation the floating editor is currently showing; '' means hidden. */
@ObservedV2
export class ReaderNoteEditorState {
  private static instance: ReaderNoteEditorState | undefined = undefined;
  static get shared(): ReaderNoteEditorState {
    if (!ReaderNoteEditorState.instance) { ReaderNoteEditorState.instance = new ReaderNoteEditorState(); }
    return ReaderNoteEditorState.instance;
  }

  @Trace noteId: string = '';

  open(id: string): void {
    if (id) { this.noteId = id; }
  }

  close(): void { this.noteId = ''; }

  static colors: string[] = ['#F6D365', '#8FD3A8', '#8CC5F8', '#F29CB1', '#C4B5FD'];
  static label(type: ReadingNoteType): string {
    return type === 'underline' ? '下划线' : type === 'note' ? '想法' : '高亮';
  }

  static findNote(notes: ReadingNote[], id: string): ReadingNote | undefined {
    for (const note of notes) {
      if (note.id === id) { return note; }
    }
    return undefined;
  }
}
