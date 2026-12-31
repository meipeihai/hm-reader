import { taskpool } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalFiles } from '../files/LocalFiles';
import { EpubAssets } from './EpubAssets';
import { EpubFontFace } from './EpubCss';
import { emptyEpubMetadata, EpubDocument, EpubMetadata, EpubPublication } from './EpubDocument';
import { EpubZip } from './EpubZip';
import { TextCache } from './TextCache';

interface EpubCacheMeta {
  title: string; author: string; cover: string; characterCount: number; images: string[]; parser?: number;
  metadata?: EpubMetadata; fontFaces?: EpubFontFace[];
  /** Size of the matching document cache; a mismatch forces a rebuild instead of reading half-written data. */
  documentBytes?: number;
}

/** Bump when parser output gains structure so older caches are rebuilt once. */
const EPUB_PARSER_VERSION: number = 5;

const EPUB_CACHE_FILE: string = 'document.dgc';

/**
 * Parses an EPUB in the worker and writes the parsed document to the asset directory's
 * document cache. Only the small publication metadata crosses the taskpool boundary.
 */
@Concurrent
async function openEpub(bytes: ArrayBuffer, path: string, directory: string,
  cachePath: string, coverDirectory: string = ''): Promise<EpubCacheMeta> {
  const parserVersion: number = 5;
  if (path) {
    const size = (await fs.stat(path)).size;
    if (size > 96 * 1024 * 1024) { throw new Error('这本书超过 96 MB，请先拆分后再导入'); }
    if (size <= 0) { throw new Error('文件为空，请重新选择'); }
  }
  if (cachePath) {
    // Check only metadata + the body size first: a valid cache never needs a second full decode here.
    const cachedMeta = await TextCache.readMeta(cachePath);
    if (cachedMeta && fs.accessSync(cachePath)) {
      try {
        const previous = JSON.parse(cachedMeta) as EpubCacheMeta;
        if (previous.parser === parserVersion &&
          (previous.documentBytes === undefined || (await fs.stat(cachePath)).size === previous.documentBytes)) {
          return previous;
        }
      } catch (_error) { /* Rebuild below. */ }
    }
  }
  const publication = await EpubAssets.open(path ? await LocalFiles.read(path, 96 * 1024 * 1024) : bytes,
    directory, coverDirectory || directory);
  const meta: EpubCacheMeta = { title: publication.title, author: publication.author, cover: publication.cover,
    characterCount: publication.characterCount, images: publication.images, parser: parserVersion,
    metadata: publication.metadata, fontFaces: publication.fontFaces };
  if (cachePath) {
    await TextCache.write(cachePath, publication.document);
    meta.documentBytes = (await fs.stat(cachePath)).size;
    await TextCache.writeMeta(cachePath, JSON.stringify(meta));
  }
  return meta;
}

/** Re-reads an archive only to recover a cover that was dropped from the cached metadata. */
@Concurrent
async function repairEpubCover(path: string, coverDirectory: string): Promise<string> {
  try {
    const bytes = await LocalFiles.read(path, 96 * 1024 * 1024);
    const archive = new EpubZip(bytes);
    const publication = await EpubDocument.parse((entry: string) => archive.text(entry),
      (entry: string) => archive.entries.has(entry));
    if (!publication.cover) { return ''; }
    const data = await archive.read(publication.cover);
    const checksum = archive.entries.get(publication.cover)?.checksum.toString(16).padStart(8, '0') ?? '';
    return await EpubAssets.writeImage(coverDirectory, publication.cover, data, checksum);
  } catch (_error) {
    return '';
  }
}

export class EpubStore {
  /** Returns a usable cover path, repairing books whose previous import lost the cover from disk. */
  static async ensureCover(path: string, directory: string, coverDirectory: string): Promise<string> {
    try {
      const publication = await EpubStore.openFile(path, directory, coverDirectory);
      if (publication.cover && fs.accessSync(publication.cover.replace(/^file:\/\//, ''))) { return publication.cover; }
    } catch (_error) { /* Fall through to a direct archive repair. */ }
    try {
      return await taskpool.execute(repairEpubCover, path, coverDirectory) as string;
    } catch (_error) {
      return '';
    }
  }

  static async open(bytes: ArrayBuffer, directory: string, coverDirectory: string = ''): Promise<EpubPublication> {
    const cachePath = `${directory}/${EPUB_CACHE_FILE}`;
    const task = new taskpool.Task(openEpub, bytes, '', directory, cachePath, coverDirectory || directory);
    // Hand ownership over instead of serialising a second copy across the taskpool boundary.
    task.setTransferList(bytes.byteLength > 0 ? [bytes] : []);
    const meta = await taskpool.execute(task) as EpubCacheMeta;
    return EpubStore.restore(meta, cachePath);
  }

  /**
   * Opens a book from disk. A previously parsed book is restored directly from its private
   * document cache without touching the ZIP or the taskpool again.
   */
  static async openFile(path: string, directory: string, coverDirectory: string = ''): Promise<EpubPublication> {
    const cachePath = `${directory}/${EPUB_CACHE_FILE}`;
    const cached = await EpubStore.readCached(cachePath);
    if (cached) { return cached; }
    const meta = await taskpool.execute(openEpub, new ArrayBuffer(0), path, directory, cachePath,
      coverDirectory || directory) as EpubCacheMeta;
    const publication = await EpubStore.restore(meta, cachePath);
    return publication;
  }

  private static async readCached(cachePath: string): Promise<EpubPublication | undefined> {
    try {
      if (!fs.accessSync(cachePath) || !fs.accessSync(`${cachePath}.meta`)) { return undefined; }
      const meta = JSON.parse(await fs.readText(`${cachePath}.meta`)) as EpubCacheMeta;
      if (meta.parser !== EPUB_PARSER_VERSION) { return undefined; }
      // A half-written cache (meta/body mismatch) is rebuilt instead of surfacing mismatched pages.
      if (meta.documentBytes !== undefined && (await fs.stat(cachePath)).size !== meta.documentBytes) { return undefined; }
      const document = await TextCache.read(cachePath);
      if (!document) { return undefined; }
      return new EpubPublication(meta.title, meta.author, meta.cover, document, meta.characterCount, meta.images,
        meta.metadata ?? emptyEpubMetadata(), meta.fontFaces ?? []);
    } catch (_error) {
      return undefined;
    }
  }

  private static async restore(meta: EpubCacheMeta, cachePath: string): Promise<EpubPublication> {
    const document = await TextCache.read(cachePath);
    if (!document) { throw new Error('无法打开这本书，请重试'); }
    return new EpubPublication(meta.title, meta.author, meta.cover, document, meta.characterCount, meta.images,
      meta.metadata ?? emptyEpubMetadata(), meta.fontFaces ?? []);
  }
}
