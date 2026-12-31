import { taskpool } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalFiles } from '../files/LocalFiles';
import { TextCache } from './TextCache';
import { TextDocument } from './TextDocument';

export interface ReadingTextSnapshot { encoding: string; characterCount: number; }
export interface ReadingCacheMeta { encoding: string; characterCount: number; paragraphCount: number; chapterCount: number; }

@Concurrent
async function readTextFile(path: string): Promise<ReadingTextSnapshot> {
  const size = (await fs.stat(path)).size;
  if (size > 48 * 1024 * 1024) { throw new Error('这本书超过 48 MB，请先拆分后再导入'); }
  if (size <= 0) { throw new Error('文件为空，请重新选择'); }
  const decoded = TextDocument.decode(await LocalFiles.read(path, 48 * 1024 * 1024));
  return { encoding: decoded.encoding, characterCount: decoded.text.length };
}

/**
 * Parses a book inside the worker and stores the result in the private document cache.
 * Only a tiny metadata record crosses the taskpool boundary, so large novels can no longer
 * hit the 16 MB result serialization limit.
 */
@Concurrent
async function cacheTextFile(path: string, cachePath: string): Promise<ReadingCacheMeta> {
  const size = (await fs.stat(path)).size;
  if (size > 48 * 1024 * 1024) { throw new Error('这本书超过 48 MB，请先拆分后再导入'); }
  if (size <= 0) { throw new Error('文件为空，请重新选择'); }
  const decoded = TextDocument.decode(await LocalFiles.read(path, 48 * 1024 * 1024));
  const document = new TextDocument(decoded.text);
  await TextCache.write(cachePath, document);
  return { encoding: decoded.encoding, characterCount: decoded.text.length,
    paragraphCount: document.paragraphs.length, chapterCount: document.chapters.length };
}

export class ReadingWorker {
  static async inspectFile(path: string): Promise<ReadingTextSnapshot> {
    return await taskpool.execute(readTextFile, path) as ReadingTextSnapshot;
  }

  /** Re-opens an already cached book with a single cache read; parses once otherwise. */
  static async openFile(path: string, cachePath: string): Promise<TextDocument> {
    const cached = await TextCache.read(cachePath);
    if (cached) { return cached; }
    await taskpool.execute(cacheTextFile, path, cachePath) as ReadingCacheMeta;
    const document = await TextCache.read(cachePath);
    if (!document) { throw new Error('无法打开这本书，请重试'); }
    return document;
  }

}
