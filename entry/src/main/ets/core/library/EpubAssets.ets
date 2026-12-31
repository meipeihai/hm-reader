import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalFiles } from '../files/LocalFiles';
import { FontValidation } from '../fonts/FontValidation';
import { EpubFontFace } from './EpubCss';
import { EpubFonts } from './EpubFonts';
import { EpubXml, EpubXmlNode } from './EpubXml';
import { EpubZip } from './EpubZip';
import { EpubDocument, EpubPublication } from './EpubDocument';
import { TextFontFace } from './TextDocument';

const EPUB_READ_LIMIT: number = 96 * 1024 * 1024;
const EMBEDDED_FONT_LIMIT: number = 24 * 1024 * 1024;
const EMBEDDED_FONT_TOTAL: number = 64 * 1024 * 1024;
const EMBEDDED_FONT_COUNT: number = 16;

/**
 * EPUB resource extraction. Only the cover is written eagerly at open time;
 * body illustrations are inflated on demand so large books open promptly.
 */
export class EpubAssets {
  private static archive: EpubZip | undefined = undefined;
  private static epubPath: string = '';
  private static directory: string = '';
  private static resolved: Map<string, string> = new Map();
  private static pending: Map<string, Promise<string>> = new Map();
  private static listeners: Set<() => void> = new Set();
  private static encryption: Map<string, string> | undefined = undefined;
  private static identifier: string = '';

  static observe(listener: () => void): () => void {
    EpubAssets.listeners.add(listener);
    return (): void => { EpubAssets.listeners.delete(listener); };
  }

  /** Identifies the open archive so resource caches can be scoped per book. */
  static sessionKey(): string { return EpubAssets.epubPath; }

  private static notify(): void {
    EpubAssets.listeners.forEach((listener: () => void) => listener());
  }

  static attach(epubPath: string, directory: string): void {
    if (EpubAssets.epubPath === epubPath && EpubAssets.directory === directory && EpubAssets.archive) { return; }
    EpubAssets.detach();
    EpubAssets.epubPath = epubPath;
    EpubAssets.directory = directory;
  }

  static detach(): void {
    EpubAssets.archive = undefined;
    EpubAssets.epubPath = '';
    EpubAssets.directory = '';
    EpubAssets.encryption = undefined;
    EpubAssets.identifier = '';
    EpubAssets.resolved.clear();
    EpubAssets.pending.clear();
    EpubAssets.notify();
  }

  private static async currentArchive(): Promise<EpubZip> {
    if (EpubAssets.archive) { return EpubAssets.archive; }
    if (!EpubAssets.epubPath || !EpubAssets.directory) { throw new Error('书籍资源尚未就绪'); }
    const bytes = await LocalFiles.read(EpubAssets.epubPath, EPUB_READ_LIMIT);
    EpubAssets.archive = new EpubZip(bytes);
    return EpubAssets.archive;
  }

  /** Reads a raw archive entry without decoding ZIP padding; used by the fixed-layout renderer. */
  static async readEntry(path: string): Promise<ArrayBuffer> {
    const archive = await EpubAssets.currentArchive();
    return archive.read(path);
  }

  static async readText(path: string): Promise<string> {
    const archive = await EpubAssets.currentArchive();
    return archive.text(path);
  }

  static async entryExists(path: string): Promise<boolean> {
    const archive = await EpubAssets.currentArchive();
    return archive.entries.has(path);
  }

  static async entrySize(path: string): Promise<number> {
    const archive = await EpubAssets.currentArchive();
    return archive.entries.get(path)?.size ?? 0;
  }

  /** Parses META-INF/encryption.xml and the package unique identifier for font obfuscation keys. */
  private static async loadEncryption(archive: EpubZip): Promise<void> {
    if (EpubAssets.encryption) { return; }
    const algorithms: Map<string, string> = new Map();
    EpubAssets.encryption = algorithms;
    try {
      if (archive.entries.has('META-INF/encryption.xml')) {
        const tree = EpubXml.parse(await archive.text('META-INF/encryption.xml'));
        for (const data of tree.all('encrypteddata')) {
          const algorithm = data.all('encryptionmethod')[0]?.attr('algorithm') ?? '';
          const uri = data.all('cipherreference')[0]?.attr('uri') ?? '';
          if (!algorithm || !uri) { continue; }
          try { algorithms.set(EpubXml.path('', uri), algorithm); } catch (_error) { /* Ignore malformed URI. */ }
        }
      }
      if (archive.entries.has('META-INF/container.xml')) {
        const container = EpubXml.parse(await archive.text('META-INF/container.xml'));
        const root = container.all('rootfile')[0];
        const packagePath = root ? EpubXml.path('', root.attr('full-path')) : '';
        if (packagePath && archive.entries.has(packagePath)) {
          const tree = EpubXml.parse(await archive.text(packagePath));
          const packageNode = tree.all('package')[0];
          const metadata = tree.all('metadata')[0];
          if (packageNode && metadata) {
            const wanted = packageNode.attr('unique-identifier');
            const identifiers = metadata.all('identifier');
            const chosen = identifiers.find((node: EpubXmlNode) => node.attr('id') === wanted) ?? identifiers[0];
            EpubAssets.identifier = chosen?.text.trim() ?? '';
          }
        }
      }
    } catch (_error) { /* Missing or broken encryption metadata leaves the book readable. */ }
  }

  private static async readFrom(archive: EpubZip, path: string): Promise<ArrayBuffer> {
    await EpubAssets.loadEncryption(archive);
    const data = await archive.read(path);
    const algorithm = EpubAssets.encryption?.get(path) ?? '';
    if (!algorithm) { return data; }
    if (EpubFonts.isFontObfuscation(algorithm)) {
      return EpubFonts.deobfuscate(data, algorithm, EpubAssets.identifier);
    }
    throw new Error('暂不支持已加密保护的 EPUB 书籍');
  }

  /** Reads a resource applying legal EPUB font deobfuscation (IDPF/Adobe), never DRM decryption. */
  static async readResource(path: string): Promise<ArrayBuffer> {
    const archive = await EpubAssets.currentArchive();
    return EpubAssets.readFrom(archive, path);
  }

  private static async inflate(compressed: Uint8Array, expected: number): Promise<ArrayBuffer> {
    const input = compressed.buffer.slice(compressed.byteOffset, compressed.byteOffset + compressed.byteLength) as ArrayBuffer;
    const zip = await zlib.createZip();
    const output = new ArrayBuffer(expected + 1);
    const stream: zlib.ZStream = { nextIn: input, availableIn: input.byteLength,
      nextOut: output, availableOut: output.byteLength };
    const initialized = await zip.inflateInit2(stream, 15);
    if (initialized !== zlib.ReturnStatus.OK) { throw new Error('字体表解压失败'); }
    try {
      const status = await zip.inflate(stream, zlib.CompressFlushMode.FINISH);
      const state = await zip.getZStream();
      if (status !== zlib.ReturnStatus.STREAM_END || state.totalOut !== expected || state.totalIn !== input.byteLength) {
        throw new Error('字体表解压失败');
      }
      return output.slice(0, expected);
    } finally { await zip.inflateEnd(stream); }
  }

  static async writeImage(directory: string, source: string, data: ArrayBuffer,
    checksum: string = ''): Promise<string> {
    // Covers use nested per-book folders (covers/<id>), so missing parents must be created too.
    if (!fs.accessSync(directory)) { await fs.mkdir(directory, true); }
    const key = `${directory}|${source}`;
    const extension = /\.(jpe?g|png|gif|webp|bmp|svg)$/i.exec(source)?.[1] ?? 'image';
    const slice = source.replace(/[^a-zA-Z0-9]/g, '');
    // The ZIP directory already carries the CRC; hash the entry name only as a fallback.
    let digest = checksum;
    if (!digest) {
      let hash = 2166136261;
      for (let index = 0; index < source.length; index++) {
        hash = Math.imul(hash ^ source.charCodeAt(index), 16777619) >>> 0;
      }
      digest = hash.toString(16).padStart(8, '0');
    }
    const destination = `${directory}/img-${digest}-${slice.slice(-16)}.${extension}`;
    const cached = EpubAssets.resolved.get(key);
    if (cached && fs.accessSync(cached.replace(/^file:\/\//, '')) &&
      (await fs.stat(cached.replace(/^file:\/\//, ''))).size === data.byteLength) { return cached; }
    if (!fs.accessSync(destination) || (await fs.stat(destination)).size !== data.byteLength) {
      const temporary = `${destination}.tmp`;
      const file = await fs.open(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        let offset: number = 0;
        while (offset < data.byteLength) {
          const written = await fs.write(file.fd, data.slice(offset));
          if (written <= 0) { throw new Error('书籍插图保存失败，请检查设备存储空间'); }
          offset += written;
        }
        await fs.fsync(file.fd);
      } finally { await fs.close(file); }
      if (fs.accessSync(destination)) { await fs.unlink(destination); }
      await fs.rename(temporary, destination);
    }
    const uri = `file://${destination}`;
    EpubAssets.resolved.set(key, uri);
    return uri;
  }

  static cachedUri(source: string): string {
    return EpubAssets.resolved.get(`${EpubAssets.directory}|${source}`) ?? '';
  }

  static resolve(source: string): Promise<string> {
    if (!source || source.startsWith('file://')) { return Promise.resolve(source); }
    const cached = EpubAssets.cachedUri(source);
    if (cached) { return Promise.resolve(cached); }
    const pending = EpubAssets.pending.get(source);
    if (pending) { return pending; }
    const task = (async (): Promise<string> => {
      const archive = await EpubAssets.currentArchive();
      const data = await archive.read(source);
      const checksum = archive.entries.get(source)?.checksum.toString(16).padStart(8, '0') ?? '';
      const uri = await EpubAssets.writeImage(EpubAssets.directory, source, data, checksum);
      EpubAssets.notify();
      return uri;
    })();
    EpubAssets.pending.set(source, task);
    task.finally(() => EpubAssets.pending.delete(source)).catch(() => false);
    return task;
  }

  /** Validates and writes one decoded embedded typeface so the UI can register it as a local font. */
  private static async writeFont(directory: string, face: EpubFontFace, data: ArrayBuffer,
    checksum: string): Promise<TextFontFace | undefined> {
    try {
      FontValidation.validate(data);
    } catch (_error) {
      return undefined;
    }
    const extension = EpubFonts.signature(data) === 'OTTO' ? 'otf' : 'ttf';
    const digest = checksum || EpubFonts.signature(data).slice(0, 4).toLowerCase();
    const destination = `${directory}/epub-font-${digest}.${extension}`;
    if (!fs.accessSync(destination) || (await fs.stat(destination)).size !== data.byteLength) {
      if (!fs.accessSync(directory)) { await fs.mkdir(directory, true); }
      await LocalFiles.write(destination, data);
    }
    const family = face.family.replace(/["']/g, '').trim().slice(0, 60) || 'Book';
    return { family, familyName: `DuskGlowEpub_${digest}`, path: destination };
  }

  /** Decodes TTF/OTF/TTC/WOFF containers to standalone SFNT, then validates and stores them. */
  private static async toSfnt(data: ArrayBuffer): Promise<ArrayBuffer | undefined> {
    if (EpubFonts.isSfnt(data)) { return data; }
    const signature = EpubFonts.signature(data);
    if (signature === 'ttcf') { return EpubFonts.fromCollection(data); }
    if (signature === 'wOFF') {
      return EpubFonts.fromWoff(data, (compressed: Uint8Array, expected: number): Promise<ArrayBuffer> =>
        EpubAssets.inflate(compressed, expected));
    }
    return undefined;
  }

  private static async extractFonts(archive: EpubZip, directory: string, publication: EpubPublication): Promise<void> {
    let total: number = 0;
    for (const face of publication.fontFaces.slice(0, EMBEDDED_FONT_COUNT)) {
      const entry = archive.entries.get(face.path);
      if (!entry || entry.size < 12 || entry.size > EMBEDDED_FONT_LIMIT || total + entry.size > EMBEDDED_FONT_TOTAL) { continue; }
      total += entry.size;
      try {
        const raw = await EpubAssets.readFrom(archive, face.path);
        const sfnt = await EpubAssets.toSfnt(raw);
        if (!sfnt) {
          console.warn('[DuskGlow] embedded font format unsupported for reflow: ' + face.path);
          continue;
        }
        const written = await EpubAssets.writeFont(directory, face, sfnt,
          entry.checksum.toString(16).padStart(8, '0'));
        if (written) { publication.document.embeddedFonts.push(written); }
      } catch (error) {
        console.warn('[DuskGlow] embedded font skipped: ' + (error as Error).message);
      }
    }
  }

  static async open(bytes: ArrayBuffer, directory: string, coverDirectory: string = ''): Promise<EpubPublication> {
    // The asset folder must exist before the document cache is written, even when the book has no fonts.
    if (directory && !fs.accessSync(directory)) { await fs.mkdir(directory, true); }
    const archive = new EpubZip(bytes);
    const publication = await EpubDocument.parse((path: string) => archive.text(path),
      (path: string) => archive.entries.has(path));
    let coverUri = '';
    if (publication.cover) {
      try {
        // Covers live outside the removable -assets cache so clearing illustrations never clears them.
        coverUri = await EpubAssets.writeImage(coverDirectory || directory, publication.cover,
          await archive.read(publication.cover),
          archive.entries.get(publication.cover)?.checksum.toString(16).padStart(8, '0') ?? '');
      } catch (_error) { /* A damaged cover must never block opening the book. */ }
    }
    EpubAssets.encryption = undefined;
    await EpubAssets.extractFonts(archive, directory, publication);
    return new EpubPublication(publication.title, publication.author, coverUri,
      publication.document, publication.characterCount, publication.images, publication.metadata, publication.fontFaces);
  }
}
