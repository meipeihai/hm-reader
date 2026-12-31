import { ReadingNoteStore } from '../../core/reading/ReadingNoteStore';
import { DEFAULT_NOTE_COLOR } from '../../core/reading/ReadingNoteModels';
import { ReaderViewModel } from './ReaderViewModel';

/** JS proxy shape exposed to the fixed-layout Web page. */
export interface FixedSelectionProxy {
  onSelection: (text: string) => void;
}

/** Persists text selected inside a fixed-layout Web page as a highlight note. */
export class FixedSelectionBridge {
  private vm: ReaderViewModel | undefined = undefined;
  bind(vm: ReaderViewModel): void { this.vm = vm; }

  onSelection(text: string): void {
    void this.save(text);
  }

  private async save(text: string): Promise<void> {
    const vm = this.vm;
    if (!text || !vm?.book) { return; }
    try {
      await ReadingNoteStore.shared.addNote(vm.book.id, vm.book.title,
        vm.chapterTitle || '固定版式', '', text.trim().slice(0, 240), 'highlight', DEFAULT_NOTE_COLOR, vm.readOffset);
    } catch (error) {
      console.warn('[DuskGlow] fixed-page selection save failed: ' + (error as Error).message);
    }
  }
}
