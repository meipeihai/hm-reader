import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileUri, hash } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { Palette, ReaderType } from '../theme/Tokens';
import { BookItem, ShelfMediaType } from './BookItem';
import { TextDocument } from './TextDocument';
import { ReadingWorker, ReadingTextSnapshot } from './ReadingWorker';
import { ReaderMode, readerMode } from './ReaderMode';
import { ReaderLayout } from './ReaderLayout';
import { makeLayoutTemplate, MAX_LAYOUT_TEMPLATES, ReaderLayoutTemplate, restoreLayoutTemplates, serializeLayoutTemplates } from './ReaderLayoutTemplate';
import { EpubStore } from './EpubStore';
import { EpubPublication } from './EpubDocument';
import { ReadingBookmark } from './ReadingBookmark';
import { LibrarySnapshot } from '../backup/BackupManifest';
import { CoverStore } from './CoverStore';
import { BookMetadata, emptyBookMetadata } from './BookMetadata';
import { LocalFiles } from '../files/LocalFiles';
import { util } from '@kit.ArkTS';
import { EpubZip } from './EpubZip';
import { ComicArchive } from './ComicArchive';
import { TextImportConverter } from './TextImportConverter';
import { RecycleBinModel, RecycleBinStore } from './RecycleBinStore';

interface BackupPlanItem {
  book: BookItem;
  original: string;
  custom: string;
}

export class ImportResult {
  readonly book: BookItem;
  readonly duplicate: boolean;
  readonly warning: string;
  constructor(book: BookItem, duplicate: boolean, warning: string = '') { this.book = book; this.duplicate = duplicate; this.warning = warning; }
}

/** Shared local library service. Source URIs are copied while picker authorization is valid. */
@ObservedV2
export class LibraryStore {
  private static instance: LibraryStore | undefined = undefined;
  static get shared(): LibraryStore {
    if (!LibraryStore.instance) {
      LibraryStore.instance = new LibraryStore();
    }
    return LibraryStore.instance;
  }
  static readonly maxFileBytes: number = 96 * 1024 * 1024;
  static readonly maxBackupBytes: number = 200 * 1024 * 1024;
  @Trace books: BookItem[] = [];
  @Trace bookmarks: ReadingBookmark[] = [];
  @Trace error: string = '';
  @Trace warning: string = '';
  @Trace ready: boolean = false;
  @Trace fontSize: number = ReaderType.defaultSize;
  @Trace turnMode: ReaderMode = ReaderMode.Scroll;
  @Trace readerLayout: ReaderLayout = new ReaderLayout();
  @Trace templates: ReaderLayoutTemplate[] = [];
  private directory: string = '';
  private prefs: preferences.Preferences | undefined = undefined;
  /** Small one-book hot cache: re-opening the same book never refetches its document. */
  private recentBookId: string = '';
  private recentDocument: TextDocument | undefined = undefined;
  /** Per-book typography and extended metadata, mirrored from Preferences. */
  private bookLayouts: Map<string, string> = new Map();
  private tocStates: Map<string, string> = new Map();
  private aloudPositions: Map<string, number> = new Map();
  private bookMeta: Map<string, BookMetadata> = new Map();
  /** Byte size of each book file, refreshed on start and import; 0 when the file is gone. */
  private fileSizes: Map<string, number> = new Map();

  epubFilePath(book: BookItem): string { return `${this.directory}/${book.fileName}`; }
  epubAssetsDirectory(book: BookItem): string { return `${this.directory}/${book.id}-assets`; }
  /** Embedded covers persist outside the removable illustration cache. */
  coverDirectory(id: string): string { return `${this.directory}/covers/${id}`; }
  /** The private folder book files live in, shared with the recycle bin. */
  storageDirectory(): string { return this.directory; }
  /** File size in bytes for shelf sorting; 0 while unknown. */
  sizeOf(id: string): number { return this.fileSizes.get(id) ?? 0; }

  private static fileSizeOf(path: string): number {
    try { return fs.statSync(path).size; } catch (_) { return 0; }
  }
  private writeQueue: Promise<void> = Promise.resolve();

  async initialize(context: common.Context, storageName: string = 'local_library_v1'): Promise<void> {
    try {
      if (!/^[a-z0-9_]+$/i.test(storageName)) { throw new Error('书库初始化失败'); }
      this.directory = `${context.filesDir}/${storageName === 'local_library_v1' ? 'books' : storageName}`;
      if (!fs.accessSync(this.directory)) {
        await fs.mkdir(this.directory);
      }
      this.prefs = await preferences.getPreferences(context, { name: storageName });
      const stored = await this.prefs.getAll() as Record<string, preferences.ValueType>;
      const books: BookItem[] = [];
      const missingCovers: string[] = [];
      for (const key of Object.keys(stored)) {
        if (key.startsWith('book_') && typeof stored[key] === 'string') {
          try {
            const book = JSON.parse(stored[key] as string) as BookItem;
            if (!/^[a-f0-9]{64}$/i.test(book.id) || key !== `book_${book.id}` ||
              (book.fileName !== `${book.id}.txt` && book.fileName !== `${book.id}.epub` && book.fileName !== `${book.id}.pdf` && book.fileName !== `${book.id}.cbz`) ||
              typeof book.title !== 'string' || !Number.isFinite(book.characterCount) || book.characterCount <= 0 ||
              !Number.isFinite(book.readOffset) || !Number.isFinite(book.importedAt)) { throw new Error('invalid book'); }
            const offset = Math.max(0, Math.min(book.characterCount, book.readOffset));
            let original = this.localCover(book.coverPath);
            const custom = this.localCover(book.customCoverPath);
            // Legacy installs stored EPUB covers in the removable -assets cache; refill them after startup.
            if (!original && book.fileName.endsWith('.epub') && fs.accessSync(`${this.directory}/${book.fileName}`)) {
              missingCovers.push(book.id);
            }
            books.push(new BookItem(book.title, typeof book.author === 'string' ? book.author : '未知作者',
              book.progress >= 1 ? 1 : offset / book.characterCount, Palette.blueTop, Palette.blueBottom,
              book.id, book.fileName, book.encoding, book.characterCount, offset, book.importedAt,
              Number.isFinite(book.lastReadAt) ? book.lastReadAt : 0, original, custom,
              // Shelf organization came later: records without it load as unplaced, ungrouped local ebooks.
              Number.isFinite(book.sortOrder) ? Math.max(0, book.sortOrder) : 0,
              typeof book.folderId === 'string' ? book.folderId : '', typeof book.mediaType === 'string' ? book.mediaType : ''));
            this.fileSizes.set(book.id, LibraryStore.fileSizeOf(`${this.directory}/${book.fileName}`));
          } catch (_) {
            this.warning = '部分书籍信息异常，其他书籍仍可正常阅读';
          }
        }
      }
      this.books = books.sort((a: BookItem, b: BookItem) => a.sortOrder - b.sortOrder || b.importedAt - a.importedAt);
      for (const key of Object.keys(stored)) {
        if (key.startsWith('aloud_pos_')) {
          const id = key.slice('aloud_pos_'.length);
          const value = Number(stored[key]);
          if (/^[a-f0-9]{64}$/i.test(id) && Number.isFinite(value) && value >= 0) { this.aloudPositions.set(id, value); }
          continue;
        }
        if (typeof stored[key] !== 'string') { continue; }
        if (key.startsWith('reader_layout_')) {
          const id = key.slice('reader_layout_'.length);
          if (/^[a-f0-9]{64}$/i.test(id)) { this.bookLayouts.set(id, stored[key] as string); }
        } else if (key.startsWith('toc_state_')) {
          const id = key.slice('toc_state_'.length);
          if (/^[a-f0-9]{64}$/i.test(id)) { this.tocStates.set(id, stored[key] as string); }
        } else if (key.startsWith('meta_')) {
          const id = key.slice('meta_'.length);
          if (!/^[a-f0-9]{64}$/i.test(id)) { continue; }
          try {
            const parsed = JSON.parse(stored[key] as string) as BookMetadata;
            this.bookMeta.set(id, {
              publisher: typeof parsed.publisher === 'string' ? parsed.publisher : '',
              language: typeof parsed.language === 'string' ? parsed.language : '',
              description: typeof parsed.description === 'string' ? parsed.description : '',
              identifier: typeof parsed.identifier === 'string' ? parsed.identifier : '',
              series: typeof parsed.series === 'string' ? parsed.series : '',
              date: typeof parsed.date === 'string' ? parsed.date : '',
              fixedLayout: parsed.fixedLayout === true
            });
          } catch (_error) { /* Extended metadata is optional. */ }
        }
      }
      try { this.bookmarks = ReadingBookmark.restore(String(stored['bookmarks'] ?? '[]')); }
      catch (_) { this.warning = '书签信息异常，书籍和阅读进度仍可正常使用'; }
      const savedFont: number = Number(await this.prefs.get('reader_font_size', ReaderType.defaultSize));
      const layoutVersion = Number(await this.prefs.get('reader_layout_version', 0)) || 0;
      const upgradeBookDefaults = layoutVersion < ReaderLayout.bookVersion;
      // Older builds shipped 20fp as the untouched default; move those readers to 18fp once.
      const storedFont = upgradeBookDefaults && savedFont === 20 ? ReaderType.defaultSize : savedFont;
      this.fontSize = Number.isFinite(storedFont)
        ? Math.max(ReaderType.min, Math.min(ReaderType.max, storedFont)) : ReaderType.defaultSize;
      if (this.fontSize !== savedFont) { await this.enqueue('reader_font_size', this.fontSize); }
      this.turnMode = readerMode(String(await this.prefs.get('reader_turn_mode', ReaderMode.Scroll)));
      this.readerLayout = ReaderLayout.restore(String(await this.prefs.get('reader_layout', '{}')),
        upgradeBookDefaults);
      try { this.templates = restoreLayoutTemplates(String(await this.prefs.get('reader_layout_templates', '[]'))); }
      catch (_) { this.templates = []; }
      if (upgradeBookDefaults) {
        await this.enqueue('reader_layout', this.readerLayout.serialize());
        await this.enqueue('reader_layout_version', ReaderLayout.bookVersion);
      }
      this.error = '';
      this.ready = true;
      if (missingCovers.length > 0) { void this.backfillCovers(missingCovers); }
    } catch (_error) {
      this.error = '书库加载失败，请重启应用后重试';
    }
  }

  /** Refills embedded covers that older builds kept inside the removable -assets cache. */
  private backfillCovers(ids: string[]): Promise<void> {
    return this.transaction(async () => {
      for (const id of ids) {
        const book = this.find(id);
        if (!book || !book.fileName.endsWith('.epub') || this.localCover(book.coverPath)) { continue; }
        const path = `${this.directory}/${book.fileName}`;
        if (!fs.accessSync(path)) { continue; }
        try {
          // Covers can be missing because the old asset folder was cleared or an import failed silently.
          const cover = await EpubStore.ensureCover(path, this.epubAssetsDirectory(book), this.coverDirectory(book.id));
          if (cover && !this.localCover(book.coverPath)) {
            const updated = book.withCovers(cover, book.customCoverPath);
            await this.commit(new Map<string, preferences.ValueType>([[`book_${book.id}`, JSON.stringify(updated)]]));
            this.books = this.books.map((item: BookItem) => item.id === book.id ? updated : item);
          }
        } catch (_) { /* keep the default cover; the next launch tries again */ }
      }
    });
  }

  find(id: string): BookItem | undefined {
    return this.books.find((book: BookItem) => book.id.toLowerCase() === id.toLowerCase());
  }

  private localCover(path: string): string {
    return typeof path === 'string' && path.startsWith(`file://${this.directory}/`) &&
      !path.slice(`file://${this.directory}/`.length).split('/').includes('..') && fs.accessSync(path.slice(7)) ? path : '';
  }

  async setCover(id: string, uri: string): Promise<void> {
    await this.storeCover(id, await CoverStore.read(uri), true);
  }

  async setCoverBytes(id: string, bytes: ArrayBuffer, custom: boolean = true): Promise<void> {
    await this.storeCover(id, await CoverStore.normalize(bytes), custom);
  }

  private async storeCover(id: string, bytes: ArrayBuffer, custom: boolean): Promise<void> {
    await this.transaction(async () => {
      const book = this.find(id);
      if (!book || !this.ready) { throw new Error('这本书已不在书库中'); }
      const path = `${this.directory}/${book.id}-cover-${Date.now()}-${Math.random().toString(36).slice(2)}.jpg`;
      const updated = custom ? book.withCovers(book.coverPath, `file://${path}`) : book.withCovers(`file://${path}`);
      try {
        await LocalFiles.write(path, bytes);
        await this.commit(new Map<string, preferences.ValueType>([[`book_${book.id}`, JSON.stringify(updated)]]));
      } catch (error) {
        if (fs.accessSync(path)) { await fs.unlink(path); }
        throw new Error((error as Error).message || '封面保存失败，请重试');
      }
      this.books = this.books.map((item: BookItem) => item.id === book.id ? updated : item);
      await this.cleanCover(custom ? book.customCoverPath : book.coverPath);
    });
  }

  private async cleanCover(uri: string): Promise<void> {
    // Embedded EPUB assets are shared with the reader and stay until the book is removed.
    const path = this.localCover(uri);
    if (path && /^\w{64}-cover-[\w-]+\.jpg$/.test(path.slice(`file://${this.directory}/`.length))) {
      try { await fs.unlink(path.slice(7)); } catch (_) { /* Unreferenced cover can be cleaned on removal. */ }
    }
  }

  async resetCover(id: string): Promise<void> {
    await this.transaction(async () => {
      const book = this.find(id);
      if (!book) { return; }
      const updated = book.withCovers(book.coverPath, '');
      await this.commit(new Map<string, preferences.ValueType>([[`book_${id}`, JSON.stringify(updated)]]));
      this.books = this.books.map((item: BookItem) => item.id === id ? updated : item);
      await this.cleanCover(book.customCoverPath);
    });
  }

  private async readBytes(path: string): Promise<ArrayBuffer> {
    const file: fs.File = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const size: number = (await fs.stat(file.fd)).size;
      if (size > LibraryStore.maxFileBytes) {
        throw new Error('这本书超过 96 MB，请先拆分后再导入');
      }
      if (size <= 0) {
        throw new Error('文件为空，请重新选择');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const chunkBytes: number = Math.min(size, 256 * 1024);
      const scratch: ArrayBuffer = new ArrayBuffer(chunkBytes);
      const target: Uint8Array = new Uint8Array(buffer);
      let offset: number = 0;
      while (offset < size) {
        const requestLength: number = Math.min(chunkBytes, size - offset);
        const count: number = await fs.read(file.fd, scratch, { offset, length: requestLength });
        if (count <= 0) {
          throw new Error('文件读取失败，请重新导入');
        }
        target.set(new Uint8Array(scratch, 0, count), offset);
        offset += count;
      }
      return buffer;
    } finally {
      await fs.close(file);
    }
  }

  /** Streams one picker URI into a private file with a fixed 256 KB window (no whole-file buffer). */
  private async copyStream(source: string, destination: string): Promise<number> {
    const input: fs.File = await fs.open(source, fs.OpenMode.READ_ONLY);
    try {
      const size: number = (await fs.stat(input.fd)).size;
      if (size > LibraryStore.maxFileBytes) {
        throw new Error('这本书超过 96 MB，请先拆分后再导入');
      }
      if (size <= 0) {
        throw new Error('文件为空，请重新选择');
      }
      const output: fs.File = await fs.open(destination, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        await LibraryStore.streamCopy(input.fd, output.fd, size);
        await fs.fsync(output.fd);
      } finally {
        await fs.close(output);
      }
      return size;
    } finally {
      await fs.close(input);
    }
  }

  private static async streamCopy(inputFd: number, outputFd: number, size: number): Promise<void> {
    const scratch: ArrayBuffer = new ArrayBuffer(Math.min(256 * 1024, Math.max(1, size)));
    let done = 0;
    while (done < size) {
      const want: number = Math.min(scratch.byteLength, size - done);
      const read: number = await fs.read(inputFd, scratch, { offset: done, length: want });
      if (read <= 0) { throw new Error('文件读取失败，请重新导入'); }
      let written = 0;
      while (written < read) {
        const count: number = await fs.write(outputFd, scratch.slice(written, read));
        if (count <= 0) { throw new Error('文件保存失败，请检查设备存储空间'); }
        written += count;
      }
      done += read;
    }
  }

  /** Writes an in-memory payload in bounded chunks so a large converted book is never copied whole. */
  private async writeChunks(path: string, payload: ArrayBuffer): Promise<void> {
    const file: fs.File = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      let offset = 0;
      while (offset < payload.byteLength) {
        const end = Math.min(payload.byteLength, offset + 256 * 1024);
        const count = await fs.write(file.fd, payload.slice(offset, end));
        if (count <= 0) { throw new Error('文件保存失败，请检查设备存储空间'); }
        offset += count;
      }
      await fs.fsync(file.fd);
    } finally {
      await fs.close(file);
    }
  }

  private static async requirePdfHeader(path: string): Promise<void> {
    const file: fs.File = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const header: ArrayBuffer = new ArrayBuffer(5);
      const count = await fs.read(file.fd, header, { offset: 0, length: 5 });
      const bytes = new Uint8Array(header, 0, Math.max(0, count));
      if (bytes.length < 5 || bytes[0] !== 0x25 || bytes[1] !== 0x50 || bytes[2] !== 0x44 || bytes[3] !== 0x46 || bytes[4] !== 0x2D) {
        throw new Error('无法识别这份 PDF 文件');
      }
    } finally {
      await fs.close(file);
    }
  }

  /** `mediaType` lets a source save file its book under the offline shelf class; imports are ebooks. */
  async importFile(uri: string, title: string = '', author: string = '',
    mediaType: ShelfMediaType = 'ebook'): Promise<ImportResult> {
    if (!this.ready || !this.prefs) {
      throw new Error('书库正在加载，请稍后再试');
    }
    let name: string = new fileUri.FileUri(uri).name;
    try {
      name = decodeURIComponent(name);
    } catch (_error) {
      // Some document providers already return a decoded display name.
    }
    if (!/\.(txt|epub|pdf|md|markdown|html|htm|cbz)$/i.test(name)) {
      throw new Error('请选择 TXT、EPUB、PDF、Markdown、HTML 或 CBZ 格式的书籍');
    }
    const sourceName: string = name;
    const comic: boolean = ComicArchive.isComic(name);
    const convertible: boolean = TextImportConverter.isConvertible(name);
    if (convertible) {
      name = name.replace(/\.(md|markdown|html|htm)$/i, '.txt');
    }
    const epub: boolean = /\.epub$/i.test(name);
    const pdf: boolean = /\.pdf$/i.test(name);
    const temporary: string = `${this.directory}/import-${Date.now()}-${Math.random().toString(36).slice(2)}.tmp`;
    let keepPath: string = temporary;
    let assetPath: string = '';
    try {
      if (convertible) {
        // Markdown / HTML side-loads are converted to plain text before they enter the TXT pipeline.
        const bytes: ArrayBuffer = await this.readBytes(uri);
        const source = new util.TextDecoder().decodeToString(new Uint8Array(bytes));
        const converted = new util.TextEncoder().encodeInto(TextImportConverter.toPlainText(name, source));
        await this.writeChunks(temporary, converted.buffer.slice(converted.byteOffset, converted.byteOffset + converted.byteLength) as ArrayBuffer);
      } else {
        // TXT / EPUB / PDF / CBZ are copied straight to a private temp file; only parsing reads them.
        await this.copyStream(uri, temporary);
      }
      if (pdf) { await LibraryStore.requirePdfHeader(temporary); }
      const id: string = (await hash.hash(temporary, 'sha256')).toLowerCase();
      const existing: BookItem | undefined = this.find(id);
      if (existing && fs.accessSync(`${this.directory}/${existing.fileName}`)) {
        return new ImportResult(existing, true);
      }
      let publication: EpubPublication | undefined = undefined;
      let decoded: ReadingTextSnapshot | undefined = undefined;
      let comicPages: string[] = [];
      if (epub) {
        assetPath = `${this.directory}/${id}-assets`;
        if (fs.accessSync(assetPath)) { await fs.rmdir(assetPath); }
        publication = await EpubStore.openFile(temporary, assetPath, this.coverDirectory(id));
      } else if (comic) {
        assetPath = `${this.directory}/${id}-assets`;
        if (fs.accessSync(assetPath)) { await fs.rmdir(assetPath); }
        comicPages = await LibraryStore.extractComic(await this.readBytes(temporary), assetPath);
      } else if (!pdf) { decoded = await ReadingWorker.inspectFile(temporary); }
      const fileName: string = `${id}.${comic ? 'cbz' : (epub ? 'epub' : (pdf ? 'pdf' : 'txt'))}`;
      const destination: string = `${this.directory}/${fileName}`;
      // A prior interrupted import may have left this private file without metadata.
      if (fs.accessSync(destination)) {
        await fs.unlink(destination);
      }
      await fs.rename(temporary, destination);
      keepPath = destination;
      this.fileSizes.set(id, LibraryStore.fileSizeOf(destination));
      const imported = new BookItem(comic ? (title || ComicArchive.titleFromName(sourceName)) : (title || publication?.title || name.replace(/\.(txt|epub|pdf)$/i, '')),
        comic ? (author || '未知作者') : (author || publication?.author || '未知作者'), 0,
        Palette.blueTop, Palette.blueBottom, id, fileName, comic ? 'cbz' : (decoded?.encoding ?? (pdf ? 'pdf' : 'epub')),
        comic ? comicPages.length : (pdf ? 1 : (publication?.characterCount ?? decoded?.characterCount ?? 0)), 0, Date.now(), 0,
        publication?.cover ?? '', '', 0, '', comic ? 'comic' : mediaType);
      // Replacing a lost file keeps the book's place and group; only a source save reclassifies it.
      const book = existing ? new BookItem(existing.title, existing.author, existing.progress, existing.coverTop, existing.coverBottom,
        existing.id, fileName, imported.encoding, imported.characterCount, existing.readOffset,
        existing.importedAt, existing.lastReadAt, publication?.cover ?? existing.coverPath, existing.customCoverPath,
        existing.sortOrder, existing.folderId, mediaType === 'source' ? 'source' : existing.mediaType) : imported;
      await this.saveBook(book);
      if (publication) {
        const meta: BookMetadata = {
          publisher: publication.metadata.publisher, language: publication.metadata.language,
          description: publication.metadata.description, identifier: publication.metadata.identifier,
          series: publication.metadata.series, date: publication.metadata.date,
          fixedLayout: publication.metadata.fixedLayout
        };
        this.bookMeta.set(id, meta);
        await this.enqueue(`meta_${id}`, JSON.stringify(meta));
      }
      this.books = [book, ...this.books.filter((item: BookItem) => item.id !== id)];
      keepPath = '';
      assetPath = '';
      // Same title and author but different content is usually the same book scanned twice.
      const similar: BookItem | undefined = this.books.find((item: BookItem) => item.id !== id &&
        LibraryStore.foldLabel(item.title) === LibraryStore.foldLabel(book.title) &&
        LibraryStore.foldLabel(item.author) === LibraryStore.foldLabel(book.author));
      return new ImportResult(book, false, similar ? `疑似重复：书库中已有《${similar.title}》（相同书名与作者）` : '');
    } finally {
      if (keepPath && fs.accessSync(keepPath)) {
        await fs.unlink(keepPath);
      }
      if (assetPath && fs.accessSync(assetPath)) { await fs.rmdir(assetPath); }
    }
  }

  bookFilePath(id: string): string {
    const book: BookItem | undefined = this.find(id);
    if (!book || !this.directory) { return ''; }
    const path = `${this.directory}/${book.fileName}`;
    return fs.accessSync(path) ? path : '';
  }

  /** Same title and author but different content is usually the same book scanned twice. */
  private static foldLabel(value: string): string {
    return value.trim().toLowerCase();
  }

  async savePdfProgress(id: string, pageIndex: number, totalPages: number, finished: boolean): Promise<void> {
    const book = this.find(id);
    if (!book || !this.prefs) { return; }
    const safeTotal = Math.max(1, Math.floor(totalPages));
    const safePage = Math.max(0, Math.min(safeTotal - 1, Math.floor(pageIndex)));
    const progress = finished ? 1 : (safePage + 1) / safeTotal;
    const updated = new BookItem(
      book.title, book.author, progress, book.coverTop, book.coverBottom,
      book.id, book.fileName, book.encoding, safeTotal, safePage,
      book.importedAt, Date.now(), book.coverPath, book.customCoverPath,
      book.sortOrder, book.folderId, book.mediaType
    );
    await this.saveBook(updated);
    this.books = this.books.map((item: BookItem) => item.id === id ? updated : item);
  }

  async readBook(id: string): Promise<TextDocument> {
    const started = Date.now();
    const book: BookItem | undefined = this.find(id);
    if (!book) {
      throw new Error('找不到这本书，请返回书库');
    }
    if (this.recentDocument && this.recentBookId === book.id) {
      console.info(`[DuskGlow] open-book memory ${book.fileName}: ${Date.now() - started}ms`);
      return this.recentDocument;
    }
    const path = `${this.directory}/${book.fileName}`;
    if (!fs.accessSync(path)) { throw new Error('这本书的文件已丢失，请返回书库重新导入'); }
    let document: TextDocument;
    if (book.fileName.endsWith('.cbz')) {
      document = LibraryStore.comicDocument(`${this.directory}/${book.id}-assets`);
    } else if (book.fileName.endsWith('.epub')) {
      document = (await EpubStore.openFile(path, this.epubAssetsDirectory(book), this.coverDirectory(book.id))).document;
    } else {
      document = await ReadingWorker.openFile(path, `${this.directory}/${book.id}.dgc`);
    }
    this.recentBookId = book.id;
    this.recentDocument = document;
    console.info(`[DuskGlow] open-book ready ${book.fileName}: ${Date.now() - started}ms, ` +
      `${document.paragraphs.length} paragraphs`);
    return document;
  }

  /** Extracts every page image of a CBZ archive into app-private assets; returns nothing, pages are listed by readBook. */
  private static async extractComic(bytes: ArrayBuffer, assetDirectory: string): Promise<string[]> {
    const archive = new EpubZip(bytes);
    const names: string[] = [];
    for (const name of archive.entries.keys()) { names.push(name); }
    const pages = ComicArchive.imageEntries(names);
    if (pages.length === 0) { throw new Error('漫画包里没有可识别的图片'); }
    if (pages.length > 2000) { throw new Error('漫画包页数过多，当前最多支持 2000 页'); }
    await fs.mkdir(assetDirectory);
    const written: string[] = [];
    for (let index = 0; index < pages.length; index++) {
      const data = await archive.read(pages[index]);
      const extension = (/\.([a-z0-9]+)$/i.exec(pages[index])?.[1] ?? 'jpg').toLowerCase();
      const file = `${assetDirectory}/p-${String(index + 1).padStart(4, '0')}.${extension}`;
      await LocalFiles.write(file, data, false);
      written.push(file);
    }
    return written;
  }

  private static comicDocument(assetDirectory: string): TextDocument {
    let names: string[] = [];
    try { names = fs.listFileSync(assetDirectory); } catch (_) { names = []; }
    const uris: string[] = ComicArchive.sortNames(names)
      .map((name: string): string => `file://${assetDirectory}/${name}`);
    return ComicArchive.buildDocument(uris);
  }

  async exportBook(id: string, uri: string): Promise<void> {
    const book = this.find(id);
    if (!book) { throw new Error('这本书已不在书库中'); }
    const input: fs.File = await fs.open(`${this.directory}/${book.fileName}`, fs.OpenMode.READ_ONLY);
    try {
      const size: number = (await fs.stat(input.fd)).size;
      const output: fs.File = await fs.open(uri, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        await LibraryStore.streamCopy(input.fd, output.fd, size);
        await fs.fsync(output.fd);
      } finally { await fs.close(output); }
    } finally { await fs.close(input); }
  }

  async backupBooks(directory: string): Promise<LibrarySnapshot> {
    let snapshot = new LibrarySnapshot([], []);
    await this.transaction(async () => {
      if (!this.ready) { throw new Error('书库正在加载，请稍后再试'); }
      if (this.books.length > 2000) { throw new Error('当前一次最多备份 2000 本书'); }
      // Measure the whole library first so an oversized backup fails before copying anything.
      let size = 0;
      const plan: BackupPlanItem[] = [];
      for (const book of this.books) {
        const source = `${this.directory}/${book.fileName}`;
        if (!fs.accessSync(source)) { throw new Error(`「${book.title}」的文件已丢失，请先重新导入`); }
        size += (await fs.stat(source)).size;
        let original = '';
        let custom = '';
        for (const kind of ['original', 'custom']) {
          const uri = kind === 'original' && book.fileName.endsWith('.txt') ? book.coverPath : kind === 'custom' ? book.customCoverPath : '';
          if (!uri) { continue; }
          const cover = this.localCover(uri);
          if (!cover) { throw new Error(`「${book.title}」的封面已丢失，请先更换或恢复原封面`); }
          size += (await fs.stat(cover.slice(7))).size;
          if (kind === 'original') { original = cover; } else { custom = cover; }
        }
        if (size > LibraryStore.maxBackupBytes) { throw new Error('书库体积超过 200 MB，暂不支持整库备份，请逐本导出'); }
        plan.push({ book, original, custom });
      }
      const books: BookItem[] = [];
      for (const item of plan) {
        const book = item.book;
        await fs.copyFile(`${this.directory}/${book.fileName}`, `${directory}/${book.fileName}`);
        let originalName = '';
        let customName = '';
        if (item.original) {
          originalName = `${book.id}.source-cover.jpg`;
          await fs.copyFile(item.original.slice(7), `${directory}/${originalName}`);
        }
        if (item.custom) {
          customName = `${book.id}.cover.jpg`;
          await fs.copyFile(item.custom.slice(7), `${directory}/${customName}`);
        }
        books.push(book.withCovers(originalName, customName));
      }
      snapshot = new LibrarySnapshot(books, this.bookmarks.slice());
    });
    return snapshot;
  }

  async restoreBookMetadata(id: string, saved: BookItem): Promise<void> {
    await this.updateBook(id, (book: BookItem) => new BookItem(saved.title, saved.author,
      saved.progress >= 1 ? 1 : Math.max(0, Math.min(saved.readOffset, book.characterCount)) / book.characterCount,
      book.coverTop, book.coverBottom, book.id, book.fileName, book.encoding, book.characterCount,
      Math.max(0, Math.min(saved.readOffset, book.characterCount)), Number.isFinite(saved.importedAt) ? saved.importedAt : book.importedAt,
      Number.isFinite(saved.lastReadAt) ? saved.lastReadAt : 0, book.coverPath, book.customCoverPath,
      // The arranged position travels with a backup. Groups live outside the snapshot, so membership stays local.
      Number.isFinite(saved.sortOrder) ? Math.max(0, saved.sortOrder) : book.sortOrder, book.folderId, book.mediaType));
  }

  private enqueue(key: string, value: preferences.ValueType): Promise<void> {
    return this.transaction(async () => {
      await this.commit(new Map<string, preferences.ValueType>([[key, value]]));
    });
  }

  /** Preferences writes first change a process cache. Roll that cache back when a flush fails. */
  private async commit(values: Map<string, preferences.ValueType>, removed: string[] = []): Promise<void> {
    if (!this.prefs) { throw new Error('书库正在加载，请稍后再试'); }
    const previous = new Map<string, preferences.ValueType>();
    const missing = new Set<string>();
    const keys = [...Array.from(values.keys()), ...removed];
    for (const key of keys) {
      if (await this.prefs.has(key)) { previous.set(key, await this.prefs.get(key, '')); }
      else { missing.add(key); }
    }
    try {
      for (const key of values.keys()) { await this.prefs.put(key, values.get(key)!); }
      for (const key of removed) { await this.prefs.delete(key); }
      await this.prefs.flush();
    } catch (_) {
      try {
        for (const key of previous.keys()) { await this.prefs.put(key, previous.get(key)!); }
        for (const key of missing) { await this.prefs.delete(key); }
        await this.prefs.flush();
      } catch (_) { /* Keep the last committed visible state; a later write can retry persistence. */ }
      throw new Error('保存失败，请检查设备存储空间后重试');
    }
  }

  private transaction(action: () => Promise<void>): Promise<void> {
    const pending = this.writeQueue.then(action);
    this.writeQueue = pending.catch(() => {});
    return pending;
  }

  private saveBook(book: BookItem): Promise<void> {
    return this.enqueue(`book_${book.id}`, JSON.stringify(book));
  }

  async savePosition(id: string, offset: number, finished: boolean): Promise<void> {
    await this.updateBook(id, (book: BookItem) => book.withPosition(offset, finished));
  }

  async applySyncedPosition(id: string, offset: number, finished: boolean, lastReadAt: number): Promise<void> {
    await this.updateBook(id, (book: BookItem) => {
      const bound = Math.max(1, book.characterCount);
      const pos = book.isPdf() ?
        Math.max(0, Math.min(bound - 1, Math.floor(offset))) :
        Math.max(0, Math.min(bound, Math.floor(offset)));
      const prog = finished ? 1 : (book.isPdf() ? (pos + 1) / bound : pos / bound);
      const stamp = Number.isFinite(lastReadAt) && lastReadAt > 0 ? Math.floor(lastReadAt) : Date.now();
      return new BookItem(book.title, book.author, prog, book.coverTop, book.coverBottom,
        book.id, book.fileName, book.encoding, book.characterCount, pos, book.importedAt, stamp,
        book.coverPath, book.customCoverPath, book.sortOrder, book.folderId, book.mediaType);
    });
  }

  async applySyncedMembership(id: string, folderId: string, sortOrder: number, lastReadAt: number): Promise<void> {
    await this.updateBook(id, (book: BookItem) => new BookItem(
      book.title, book.author, book.progress, book.coverTop, book.coverBottom,
      book.id, book.fileName, book.encoding, book.characterCount, book.readOffset,
      book.importedAt, Math.max(book.lastReadAt, Number.isFinite(lastReadAt) ? Math.floor(lastReadAt) : 0),
      book.coverPath, book.customCoverPath,
      Number.isFinite(sortOrder) ? Math.max(0, Math.floor(sortOrder)) : book.sortOrder,
      typeof folderId === 'string' ? folderId.slice(0, 64) : '', book.mediaType
    ));
  }

  async saveInitialPosition(id: string, offset: number): Promise<void> {
    await this.updateBook(id, (book: BookItem) =>
      book.readOffset === 0 && book.lastReadAt === 0 && book.progress === 0 ? book.withPosition(offset, false) : book);
  }

  private updateBook(id: string, transform: (book: BookItem) => BookItem): Promise<void> {
    return this.transaction(async () => {
      const book = this.find(id);
      if (!book || !this.prefs) { return; }
      const updated = transform(book);
      await this.commit(new Map<string, preferences.ValueType>([[`book_${book.id}`, JSON.stringify(updated)]]));
      this.books = this.books.map((item: BookItem) => item.id === book.id ? updated : item);
    });
  }

  async editBook(id: string, title: string, author: string): Promise<void> {
    if (!title.trim() || title.length > 200 || author.length > 200) { throw new Error('书名不能为空，书名和作者最多 200 字'); }
    await this.updateBook(id, (book: BookItem) => book.withMetadata(title, author));
  }

  async setCompleted(id: string, completed: boolean): Promise<void> {
    await this.updateBook(id, (book: BookItem) => book.withMetadata(book.title, book.author, completed));
  }

  /** Single removals share the batch path so the recycle bin and cleanup stay identical. */
  async removeBook(id: string): Promise<void> {
    await this.removeBooks([id]);
  }

  /** Batch removal shares the per-book path, so files, covers and bookmarks are cleaned alike. */
  /** Removes many books in a single Preferences commit and one metadata pass. */
  async removeBooks(ids: string[]): Promise<void> {
    if (ids.length === 0) { return; }
    await this.transaction(async () => {
      if (!this.prefs) { return; }
      const removing = new Set<string>(ids.map((id: string) => id.toLowerCase()));
      const removed = this.books.filter((book: BookItem) => removing.has(book.id.toLowerCase()));
      if (removed.length === 0) { return; }
      const bookmarks = this.bookmarks.filter((bookmark: ReadingBookmark) => !removing.has(bookmark.bookId.toLowerCase()));
      const removedKeys: string[] = [];
      for (const book of removed) {
        removedKeys.push(`book_${book.id}`, `meta_${book.id}`, `reader_layout_${book.id}`, `toc_state_${book.id}`, `aloud_pos_${book.id}`);
      }
      await this.commit(new Map<string, preferences.ValueType>([['bookmarks', JSON.stringify(bookmarks)]]), removedKeys);
      this.books = this.books.filter((book: BookItem) => !removing.has(book.id.toLowerCase()));
      this.bookmarks = bookmarks;
      for (const book of removed) {
        this.bookMeta.delete(book.id);
        this.bookLayouts.delete(book.id);
        this.tocStates.delete(book.id);
        this.aloudPositions.delete(book.id);
        this.fileSizes.delete(book.id);
        if (this.recentBookId === book.id) { this.recentBookId = ''; this.recentDocument = undefined; }
        try {
          const path = `${this.directory}/${book.fileName}`;
          const binPath = RecycleBinModel.recyclePath(this.directory, book.fileName);
          const assets = `${this.directory}/${book.id}-assets`;
          const parsed = `${this.directory}/${book.id}.dgc`;
          const parsedMeta = `${parsed}.meta`;
          const covers = this.coverDirectory(book.id);
          // The original file moves into the recycle bin instead of being deleted, so a removal can be undone.
          if (fs.accessSync(binPath)) { await fs.unlink(binPath); }
          if (fs.accessSync(path)) {
            await fs.rename(path, binPath);
            try { await RecycleBinStore.shared.add(book); } catch (_) { /* An orphan file is swept after retention. */ }
          }
          if (fs.accessSync(assets)) { await fs.rmdir(assets); }
          if (fs.accessSync(parsed)) { await fs.unlink(parsed); }
          if (fs.accessSync(parsedMeta)) { await fs.unlink(parsedMeta); }
          if (fs.accessSync(covers)) { await fs.rmdir(covers); }
        } catch (_) { /* Ignore leftover cache cleanup errors. */ }
        await this.cleanCover(book.coverPath);
        await this.cleanCover(book.customCoverPath);
      }
    });
  }

  /** Puts a recycled book back on the shelf with its original reading state and position. */
  async restoreRemoved(book: BookItem): Promise<void> {
    if (!this.prefs) { throw new Error('书库正在加载，请稍后再试'); }
    if (this.find(book.id)) { throw new Error('这本书已经回到书库'); }
    const binPath = RecycleBinModel.recyclePath(this.directory, book.fileName);
    const path = `${this.directory}/${book.fileName}`;
    if (!fs.accessSync(binPath)) { throw new Error('书籍文件已彻底清除，无法恢复'); }
    // One transaction only: nested enqueue calls would wait on their own outer write and deadlock.
    await this.transaction(async () => {
      await fs.rename(binPath, path);
      this.fileSizes.set(book.id, LibraryStore.fileSizeOf(path));
      await this.commit(new Map<string, preferences.ValueType>([[`book_${book.id}`, JSON.stringify(book)]]));
      this.books = [book, ...this.books.filter((item: BookItem) => item.id !== book.id)];
    });
  }

  /** Book ids whose stored file no longer exists; sample books without files are not counted. */
  brokenBookIds(): string[] {
    return this.books.filter((book: BookItem) => book.fileName.length > 0 &&
      !fs.accessSync(`${this.directory}/${book.fileName}`)).map((book: BookItem) => book.id);
  }

  /** Rewrites only the extended series field of the metadata record. */
  async saveSeries(id: string, series: string): Promise<void> {
    if (!this.find(id)) { throw new Error('这本书已不在书库中'); }
    const current = this.metadataFor(id);
    const next: BookMetadata = {
      publisher: current.publisher, language: current.language, description: current.description,
      identifier: current.identifier, series: series.trim().slice(0, 120), date: current.date,
      fixedLayout: current.fixedLayout
    };
    this.bookMeta.set(id, next);
    await this.enqueue(`meta_${id}`, JSON.stringify(next));
  }

  /** Re-reads an EPUB and overwrites the shelf record with the metadata found in the file. */
  async refreshMetadata(id: string): Promise<void> {
    const book = this.find(id);
    if (!book || !book.fileName.endsWith('.epub')) { throw new Error('仅 EPUB 书籍支持重新提取元数据'); }
    const path = `${this.directory}/${book.fileName}`;
    if (!fs.accessSync(path)) { throw new Error('书籍文件缺失，无法重新提取'); }
    const publication = await EpubStore.openFile(path, this.epubAssetsDirectory(book), this.coverDirectory(book.id));
    const title = publication.title.trim();
    if (!title) { throw new Error('未能从文件中提取到元数据，请检查文件是否损坏'); }
    await this.editBook(id, title, publication.author.trim() || book.author);
    if (publication.cover) {
      await this.updateBook(id, (item: BookItem) => item.withCovers(publication.cover, item.customCoverPath));
    }
    const meta: BookMetadata = {
      publisher: publication.metadata.publisher, language: publication.metadata.language,
      description: publication.metadata.description, identifier: publication.metadata.identifier,
      series: publication.metadata.series, date: publication.metadata.date,
      fixedLayout: publication.metadata.fixedLayout
    };
    this.bookMeta.set(id, meta);
    await this.enqueue(`meta_${id}`, JSON.stringify(meta));
  }

  /** Shelf organization rewrites only the books a transform changes, in one commit. */
  async arrange(transform: (book: BookItem) => BookItem): Promise<void> {
    await this.transaction(async () => {
      const books: BookItem[] = this.books.map(transform);
      const values: Map<string, preferences.ValueType> = new Map<string, preferences.ValueType>();
      for (let index = 0; index < books.length; index++) {
        if (books[index] !== this.books[index]) { values.set(`book_${books[index].id}`, JSON.stringify(books[index])); }
      }
      if (values.size === 0) { return; }
      await this.commit(values);
      this.books = books;
    });
  }


  bookmarksFor(id: string): ReadingBookmark[] {
    return this.bookmarks.filter((bookmark: ReadingBookmark) => bookmark.bookId === id)
      .sort((a: ReadingBookmark, b: ReadingBookmark) => a.offset - b.offset);
  }

  async addBookmark(bookmark: ReadingBookmark): Promise<void> {
    await this.transaction(async () => {
      const book = this.find(bookmark.bookId);
      if (!book || !this.prefs) { throw new Error('这本书已不在书库中'); }
      if (bookmark.offset > book.characterCount || this.bookmarks.length >= 10000) { throw new Error('无法添加更多书签'); }
      const bookmarks = [...this.bookmarks.filter((item: ReadingBookmark) => item.key !== bookmark.key), bookmark];
      await this.commit(new Map<string, preferences.ValueType>([['bookmarks', JSON.stringify(bookmarks)]]));
      this.bookmarks = bookmarks;
    });
  }

  async removeBookmark(key: string): Promise<void> {
    await this.transaction(async () => {
      if (!this.prefs) { throw new Error('书签正在加载，请稍后再试'); }
      const bookmarks = this.bookmarks.filter((bookmark: ReadingBookmark) => bookmark.key !== key);
      await this.commit(new Map<string, preferences.ValueType>([['bookmarks', JSON.stringify(bookmarks)]]));
      this.bookmarks = bookmarks;
    });
  }

  async saveFontSize(size: number): Promise<void> {
    await this.enqueue('reader_font_size', size);
    this.fontSize = size;
  }

  async saveReaderMode(mode: ReaderMode): Promise<void> {
    await this.enqueue('reader_turn_mode', mode);
    this.turnMode = mode;
  }

  async saveReaderLayout(layout: ReaderLayout): Promise<void> {
    await this.enqueue('reader_layout', layout.serialize());
  }

  /** Per-book typography: undefined means the book follows the global default layout. */
  bookLayout(bookId: string): ReaderLayout | undefined {
    const raw = this.bookLayouts.get(bookId);
    return raw ? ReaderLayout.restore(raw, false) : undefined;
  }

  async saveBookLayout(bookId: string, layout: ReaderLayout): Promise<void> {
    const raw = layout.serialize();
    this.bookLayouts.set(bookId, raw);
    await this.enqueue(`reader_layout_${bookId}`, raw);
  }

  /** Removes the per-book override so the book follows adaptive defaults again. */
  async removeBookLayout(bookId: string): Promise<void> {
    if (!this.bookLayouts.delete(bookId)) { return; }
    try { await this.commit(new Map<string, preferences.ValueType>(), [`reader_layout_${bookId}`]); }
    catch (_error) { /* Keeping a stale override is safer than blocking the reset. */ }
  }

  /** Persisted collapsed TOC indices for a book. */
  tocState(bookId: string): number[] {
    const raw = this.tocStates.get(bookId);
    if (!raw) { return []; }
    try {
      const parsed = JSON.parse(raw) as number[];
      return Array.isArray(parsed) ? parsed.filter((value: number) => Number.isFinite(value) && (value >= 0 || value === -1)).slice(0, 4001) : [];
    } catch (_error) { return []; }
  }

  async saveTocState(bookId: string, collapsed: number[]): Promise<void> {
    // An explicit "all expanded" state is written as a -1 marker so it is not read back as "unset".
    const raw = JSON.stringify(collapsed.length > 0 ? collapsed.slice(0, 4000) : [-1]);
    this.tocStates.set(bookId, raw);
    try { await this.enqueue(`toc_state_${bookId}`, raw); }
    catch (_error) { /* Optional navigation state; ignore write failures. */ }
  }

  /** Last sentence offset read aloud for a book, so a later session can resume there. */
  aloudOffset(bookId: string): number {
    const value = this.aloudPositions.get(bookId);
    return value !== undefined && Number.isFinite(value) && value > 0 ? value : 0;
  }

  async saveAloudOffset(bookId: string, offset: number): Promise<void> {
    if (!bookId) { return; }
    const safe = Number.isFinite(offset) && offset > 0 ? Math.floor(offset) : 0;
    if ((this.aloudPositions.get(bookId) ?? 0) === safe) { return; }
    this.aloudPositions.set(bookId, safe);
    try { await this.enqueue(`aloud_pos_${bookId}`, safe); }
    catch (_error) { /* Optional resume marker; ignore write failures. */ }
  }

  metadataFor(bookId: string): BookMetadata {
    return this.bookMeta.get(bookId) ?? emptyBookMetadata();
  }

  /** Saves a named typography template for reuse across books; oldest is replaced at capacity. */
  async saveTemplate(name: string, layout: ReaderLayout): Promise<void> {
    const entry = makeLayoutTemplate(name, layout.serialize());
    const next = [entry, ...this.templates.filter((item: ReaderLayoutTemplate) => item.name !== entry.name)]
      .slice(0, MAX_LAYOUT_TEMPLATES);
    this.templates = next;
    await this.enqueue('reader_layout_templates', serializeLayoutTemplates(next));
  }

  async removeTemplate(id: string): Promise<void> {
    const next = this.templates.filter((item: ReaderLayoutTemplate) => item.id !== id);
    if (next.length === this.templates.length) { return; }
    this.templates = next;
    await this.enqueue('reader_layout_templates', serializeLayoutTemplates(next));
  }

  /** Applies a saved template to one book without touching other books. */
  async applyTemplate(bookId: string, templateId: string): Promise<void> {
    const template = this.templates.find((item: ReaderLayoutTemplate) => item.id === templateId);
    if (!template || !bookId) { return; }
    await this.saveBookLayout(bookId, ReaderLayout.restore(template.layout, false));
  }
}
