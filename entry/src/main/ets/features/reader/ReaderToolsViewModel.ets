import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { TextDocument } from '../../core/library/TextDocument';
import { TextMatch, TextSearch } from '../../core/library/TextSearch';

const HISTORY_KEY: string = 'reader_search_history_v1';
const HISTORY_LIMIT: number = 8;

@ObservedV2
export class ReaderToolsViewModel {
  @Trace query: string = '';
  @Trace matches: TextMatch[] = [];
  @Trace searching: boolean = false;
  @Trace history: string[] = [];
  private revision: number = 0;
  private timer: number = -1;
  private prefs: preferences.Preferences | undefined = undefined;

  async initialize(context: common.Context): Promise<void> {
    if (this.prefs) { return; }
    try {
      this.prefs = await preferences.getPreferences(context, 'duskglow_reader_tools_v1');
      const raw = await this.prefs.get(HISTORY_KEY, '[]');
      const parsed = JSON.parse(raw as string) as string[];
      if (Array.isArray(parsed)) {
        this.history = parsed.filter((item: string) => typeof item === 'string' && item.trim().length > 0)
          .slice(0, HISTORY_LIMIT);
      }
    } catch (_) { /* Search history is a convenience; ignore unreadable stores. */ }
  }

  search(document: TextDocument | undefined, query: string): void {
    const revision = ++this.revision;
    this.query = query; this.matches = [];
    if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; }
    this.searching = !!document && query.trim().length > 0;
    if (!document || !this.searching) { return; }
    this.timer = setTimeout(async () => {
      this.timer = -1;
      const matches = await TextSearch.find(document, query, () => this.revision !== revision);
      if (this.revision !== revision) { return; }
      this.matches = matches; this.searching = false;
    }, 180);
  }

  /** Records a submitted or clicked query, newest first, without duplicates. */
  remember(query: string): void {
    const value = query.trim().slice(0, 100);
    if (!value) { return; }
    const next = [value, ...this.history.filter((item: string) => item !== value)].slice(0, HISTORY_LIMIT);
    if (next.length === this.history.length && next.every((item: string, index: number) => item === this.history[index])) {
      return;
    }
    this.history = next;
    if (this.prefs) {
      this.prefs.put(HISTORY_KEY, JSON.stringify(next)).then(() => this.prefs?.flush()).catch(() => {});
    }
  }

  dispose(): void { this.revision++; if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; } }
}
