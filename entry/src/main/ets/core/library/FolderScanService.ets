import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs, fileShare, fileUri, ListFileOptions, picker } from '@kit.CoreFileKit';
import { ImportResult, LibraryStore } from './LibraryStore';

/** A folder the reader authorized. `seen` maps a file's "size:mtime" to the book it became. */
export class AuthorizedFolder {
  readonly uri: string;
  readonly name: string;
  readonly addedAt: number;
  readonly seen: Record<string, string>;
  /** False when the system could not remember the grant: the folder only works until the app exits. */
  readonly persisted: boolean;

  constructor(uri: string, name: string, addedAt: number, seen: Record<string, string> = {},
    persisted: boolean = true) {
    this.uri = uri;
    this.name = name;
    this.addedAt = addedAt;
    this.seen = seen;
    this.persisted = persisted;
  }
}

/** One book file found under an authorized folder. */
export class ScannedFile {
  readonly uri: string;
  readonly path: string;
  /** "size:mtime", or '' when the file could not be measured and so is never remembered. */
  readonly key: string;

  constructor(uri: string, path: string, key: string) {
    this.uri = uri;
    this.path = path;
    this.key = key;
  }
}

/** What one scan did. */
export class ScanReport {
  added: number = 0;
  duplicates: number = 0;
  unchanged: number = 0;
  failed: number = 0;
  message: string = '';

  /** One toast line, in the order a reader meets the outcomes. */
  summary(): string {
    const parts: string[] = [];
    const skipped: number = this.duplicates + this.unchanged;
    if (this.added > 0) { parts.push(`新增 ${this.added} 本`); }
    if (skipped > 0) { parts.push(`${skipped} 本已在书库`); }
    if (this.failed > 0) { parts.push(`${this.failed} 个文件导入失败`); }
    return parts.length > 0 ? parts.join(' · ') : '该文件夹中没有找到 TXT、EPUB 或 PDF 书籍';
  }
}

/**
 * Folders the reader authorized for import.
 *
 * Access rests on the system folder picker and a persisted read grant, so no storage permission is asked for.
 * A scan imports what the folder gained since the last one; books are copied by `LibraryStore.importFile`,
 * which already discards a file whose content is on the shelf.
 */
@ObservedV2
export class FolderScanService {
  static readonly maxFiles: number = 2000;
  private static instance: FolderScanService | undefined = undefined;
  static get shared(): FolderScanService {
    if (!FolderScanService.instance) {
      FolderScanService.instance = new FolderScanService();
    }
    return FolderScanService.instance;
  }
  @Trace folders: AuthorizedFolder[] = [];
  @Trace ready: boolean = false;
  @Trace error: string = '';
  @Trace scanning: boolean = false;
  @Trace done: number = 0;
  @Trace total: number = 0;
  /** Folders the system no longer lets the app read. */
  @Trace lostUris: string[] = [];
  private prefs: preferences.Preferences | undefined = undefined;
  private stopRequested: boolean = false;

  /** Reads the saved folders once and asks for their grants again; a grant only lasts while the app runs. */
  async load(context?: common.Context): Promise<void> {
    if (!this.ready) {
      try {
        if (!context) { throw new Error('no context'); }
        this.prefs = await preferences.getPreferences(context, { name: 'shelf_folders_v1' });
        this.folders = FolderScanService.restore(String(await this.prefs.get('folders', '[]')));
        this.error = '';
        this.ready = true;
      } catch (_) {
        this.prefs = undefined;
        this.error = '已添加的文件夹加载失败，请重启应用后重试';
      }
    }
    await this.reactivate();
  }

  static restore(text: string): AuthorizedFolder[] {
    const folders: AuthorizedFolder[] = [];
    let parsed: AuthorizedFolder[] = [];
    try { parsed = JSON.parse(text) as AuthorizedFolder[]; } catch (_) { return folders; }
    if (!Array.isArray(parsed)) { return folders; }
    for (const item of parsed) {
      if (typeof item?.uri !== 'string' || !/^file:\/\//.test(item.uri) || typeof item.name !== 'string' ||
        !Number.isFinite(item.addedAt)) { continue; }
      const seen: Record<string, string> = {};
      const saved: Record<string, string> = typeof item.seen === 'object' && item.seen ? item.seen : {};
      for (const key of Object.keys(saved)) {
        if (typeof saved[key] === 'string') { seen[key] = saved[key]; }
      }
      folders.push(new AuthorizedFolder(item.uri, item.name, item.addedAt, seen, item.persisted !== false));
    }
    return folders;
  }

  /** Opens the system folder picker and keeps read access to the chosen folder across restarts. */
  async authorize(context: common.Context): Promise<AuthorizedFolder | undefined> {
    let uris: string[] = [];
    try {
      uris = await new picker.DocumentViewPicker(context).select({
        maxSelectNumber: 1, selectMode: picker.DocumentSelectMode.FOLDER
      });
    } catch (_) {
      throw new Error('无法打开文件夹列表，可改用手动选择书籍文件导入');
    }
    if (uris.length === 0) { return undefined; }
    // The temporary grant is bound to the URI exactly as the picker returned it (usually ending in "/").
    const uri: string = uris[0].trim();
    if (!uri) { return undefined; }
    let persisted: boolean = true;
    try {
      const policy: fileShare.PolicyInfo = { uri: uri, operationMode: fileShare.OperationMode.READ_MODE };
      await fileShare.persistPermission([policy]);
    } catch (_) {
      persisted = false;
    }
    const known: AuthorizedFolder | undefined =
      this.folders.find((folder: AuthorizedFolder) => FolderScanService.sameFolder(folder.uri, uri));
    this.lostUris = this.lostUris.filter((lost: string) => !FolderScanService.sameFolder(lost, uri));
    if (!persisted) {
      if (known && known.persisted) {
        this.error = '';
        return known;
      }
      // The temporary grant still scans and imports now; only a restart forgets the folder.
      this.error = '已选择文件夹（临时授权），本次可正常扫描；重启应用后需重新选择一次';
      if (known) { return known; }
      const temporary: AuthorizedFolder =
        new AuthorizedFolder(uri, FolderScanService.displayName(uri), Date.now(), {}, false);
      this.folders = [...this.folders, temporary];
      return temporary;
    }
    this.error = '';
    if (known) {
      if (known.uri === uri && known.persisted) { return known; }
      const upgraded: AuthorizedFolder = new AuthorizedFolder(uri, known.name, known.addedAt, known.seen, true);
      await this.commit(this.folders.map((item: AuthorizedFolder) => item === known ? upgraded : item));
      return upgraded;
    }
    const folder: AuthorizedFolder = new AuthorizedFolder(uri, FolderScanService.displayName(uri), Date.now());
    await this.commit([...this.folders, folder]);
    return folder;
  }

  /** Forgets a folder. Its books stay on the shelf; dropping the grant is a courtesy that may fail. */
  async forget(uri: string): Promise<void> {
    const target: AuthorizedFolder | undefined = this.folders.find((folder: AuthorizedFolder) =>
      FolderScanService.sameFolder(folder.uri, uri));
    if (!target) { return; }
    await this.commit(this.folders.filter((folder: AuthorizedFolder) => folder !== target));
    this.lostUris = this.lostUris.filter((lost: string) => !FolderScanService.sameFolder(lost, uri));
    try {
      const policy: fileShare.PolicyInfo = { uri: target.uri, operationMode: fileShare.OperationMode.READ_MODE };
      await fileShare.revokePermission([policy]);
    } catch (_) { /* The system drops the grant when the record is gone or the app is uninstalled. */ }
  }

  /** Resolves with the outcome, also when stopped early or when the folder can no longer be read. */
  async scan(folder: AuthorizedFolder, library: LibraryStore): Promise<ScanReport> {
    const report: ScanReport = new ScanReport();
    this.stopRequested = false;
    this.scanning = true;
    this.done = 0;
    this.total = 0;
    try {
      if (!library.ready) { report.message = '书库正在加载，请稍后再试'; return report; }
      let files: ScannedFile[] = [];
      try { files = await this.read(folder, report); }
      catch (error) { report.message = (error as Error).message; return report; }
      const work: ScannedFile[] = FolderScanService.pending(files, folder, library);
      report.unchanged = files.length - work.length;
      this.total = work.length;
      const seen: Record<string, string> = {};
      for (const key of Object.keys(folder.seen)) { seen[key] = folder.seen[key]; }
      for (const file of work) {
        if (this.stopRequested) { break; }
        await this.importOne(file, library, seen, report);
        this.done++;
      }
      // Books that could not be remembered are only checked again next time: the shelf discards duplicates.
      try { await this.remember(folder, seen); }
      catch (error) { report.message = (error as Error).message; }
    } finally {
      this.scanning = false;
      this.stopRequested = false;
    }
    return report;
  }

  /** Lists and measures the folder. One the system no longer opens is remembered as lost until it opens again. */
  private async read(folder: AuthorizedFolder, report: ScanReport): Promise<ScannedFile[]> {
    let paths: string[] = [];
    try { paths = await this.listing(folder); }
    catch (_) {
      if (!this.lostUris.includes(folder.uri)) { this.lostUris = [...this.lostUris, folder.uri]; }
      throw new Error('无法读取该文件夹，访问权限可能已失效，请重新选择或手动导入书籍');
    }
    this.lostUris = this.lostUris.filter((lost: string) => lost !== folder.uri);
    return this.measure(folder, FolderScanService.bookPaths(paths), report);
  }

  private async remember(folder: AuthorizedFolder, seen: Record<string, string>): Promise<void> {
    if (!folder.persisted || JSON.stringify(seen) === JSON.stringify(folder.seen)) { return; }
    await this.commit(this.folders.map((item: AuthorizedFolder) =>
      item.uri === folder.uri ? new AuthorizedFolder(item.uri, item.name, item.addedAt, seen) : item));
  }

  /** Asks the running scan to stop after the file it is importing. */
  requestStop(): void {
    this.stopRequested = true;
  }

  isLost(uri: string): boolean {
    return this.lostUris.some((lost: string) => FolderScanService.sameFolder(lost, uri));
  }

  /** Keeps the books of a listing and hides nothing else from the reader: dot entries and other formats are skipped. */
  static bookPaths(paths: string[]): string[] {
    return paths.filter((path: string) => /\.(txt|epub|pdf)$/i.test(path) && !/(^|\/)\./.test(path))
      .slice(0, FolderScanService.maxFiles);
  }

  /** The picker's grant covers the whole folder tree, so a joined URI opens the file directly. */
  static fileUri(folderUri: string, path: string): string {
    const encoded: string = path.split('/').filter((part: string) => !!part)
      .map((part: string) => encodeURIComponent(part)).join('/');
    return `${folderUri.replace(/\/+$/, '')}/${encoded}`;
  }

  /** Work a scan still has: files never seen, and seen ones whose book has left the shelf. */
  static pending(files: ScannedFile[], folder: AuthorizedFolder, library: LibraryStore): ScannedFile[] {
    return files.filter((file: ScannedFile) => {
      const bookId: string | undefined = folder.seen[file.key];
      return !file.key || !bookId || !library.find(bookId);
    });
  }

  static trimSlash(uri: string): string {
    return uri.replace(/\/+$/, '');
  }

  /** The same folder regardless of a trailing slash, which the picker includes but saved records may not. */
  static sameFolder(first: string, second: string): boolean {
    return FolderScanService.trimSlash(first) === FolderScanService.trimSlash(second);
  }

  static displayName(uri: string): string {
    const trimmed: string = uri.replace(/\/+$/, '');
    if (/^file:\/\/[^/]*$/.test(trimmed)) { return '已选文件夹'; }
    const raw: string = trimmed.slice(trimmed.lastIndexOf('/') + 1);
    try { return decodeURIComponent(raw) || '已选文件夹'; } catch (_) { return raw || '已选文件夹'; }
  }

  private async reactivate(): Promise<void> {
    for (const folder of this.folders) {
      if (!folder.persisted) { continue; }
      try {
        const policy: fileShare.PolicyInfo = { uri: folder.uri, operationMode: fileShare.OperationMode.READ_MODE };
        await fileShare.activatePermission([policy]);
        this.lostUris = this.lostUris.filter((lost: string) => lost !== folder.uri);
      } catch (_) {
        if (!this.lostUris.includes(folder.uri)) { this.lostUris = [...this.lostUris, folder.uri]; }
      }
    }
  }

  private async commit(folders: AuthorizedFolder[]): Promise<void> {
    if (!this.prefs) { throw new Error('文件夹记录正在加载，请稍后再试'); }
    try {
      const durable: AuthorizedFolder[] = folders.filter((folder: AuthorizedFolder) => folder.persisted);
      await this.prefs.put('folders', JSON.stringify(durable));
      await this.prefs.flush();
    } catch (_) {
      throw new Error('文件夹记录保存失败，请检查设备存储空间后重试');
    }
    this.folders = folders;
  }

  /**
   * Lists the folder tree. The stored URI keeps the picker's trailing slash for permission calls,
   * but file IO wants it trimmed; a provider may also only answer through its filesystem path or handle.
   */
  private async listing(folder: AuthorizedFolder): Promise<string[]> {
    const options: ListFileOptions = { recursion: true };
    const base: string = FolderScanService.trimSlash(folder.uri);
    const targets: string[] = [base];
    try {
      const path: string = new fileUri.FileUri(base).path;
      if (path && path !== base) { targets.push(path); }
    } catch (_) { /* the URI form stays as the only target */ }
    let failure: Error | undefined = undefined;
    for (const target of targets) {
      try { return await fs.listFile(target, options); } catch (error) { failure = error as Error; }
    }
    try {
      const handle: fs.File = await fs.open(base, fs.OpenMode.READ_ONLY);
      try {
        const names: string[] = [handle.name, handle.path ?? ''];
        for (const target of names) {
          if (!target || targets.includes(target)) { continue; }
          try { return await fs.listFile(target, options); } catch (error) { failure = error as Error; }
        }
      } finally { await fs.close(handle); }
    } catch (error) { failure = error as Error; }
    throw failure ?? new Error('无法读取该文件夹');
  }

  /** One bounded, mostly concurrent pass: stat through the URI first, open only as a fallback. */
  private async measure(folder: AuthorizedFolder, paths: string[], report: ScanReport): Promise<ScannedFile[]> {
    const files: ScannedFile[] = [];
    const slots: (ScannedFile | undefined)[] = new Array<ScannedFile | undefined>(paths.length).fill(undefined);
    let cursor = 0;
    let failed = 0;
    const workers: Promise<void>[] = [];
    const work = async (): Promise<void> => {
      while (!this.stopRequested) {
        const index = cursor++;
        if (index >= paths.length) { return; }
        const path = paths[index];
        const uri: string = FolderScanService.fileUri(folder.uri, path);
        try {
          const stat: fs.Stat = await FolderScanService.statFile(uri);
          if (!stat.isDirectory()) { slots[index] = new ScannedFile(uri, path, `${stat.size}:${stat.mtime}`); }
        } catch (_) { failed++; }
      }
    };
    const lanes: number = Math.min(8, paths.length);
    for (let lane = 0; lane < lanes; lane++) { workers.push(work()); }
    await Promise.all(workers);
    report.failed += failed;
    for (const slot of slots) { if (slot) { files.push(slot); } }
    return files;
  }

  /** Direct stat avoids opening every document through the provider; unsupported URIs fall back to open + fstat. */
  private static async statFile(uri: string): Promise<fs.Stat> {
    try {
      return await fs.stat(uri);
    } catch (_) {
      const file: fs.File = await fs.open(uri, fs.OpenMode.READ_ONLY);
      try { return await fs.stat(file.fd); } finally { await fs.close(file); }
    }
  }

  private async importOne(file: ScannedFile, library: LibraryStore, seen: Record<string, string>,
    report: ScanReport): Promise<void> {
    try {
      const result: ImportResult = await library.importFile(file.uri);
      if (result.duplicate) { report.duplicates++; } else { report.added++; }
      if (file.key) { seen[file.key] = result.book.id; }
    } catch (error) {
      report.failed++;
      report.message = report.message || (error as Error).message || '文件导入失败';
    }
  }
}
