import { util } from '@kit.ArkTS';
import { zlib } from '@kit.BasicServicesKit';

export class EpubZipEntry {
  readonly name: string;
  readonly method: number;
  readonly size: number;
  readonly compressedSize: number;
  readonly start: number;
  readonly checksum: number;
  constructor(name: string, method: number, size: number, compressedSize: number, start: number, checksum: number) {
    this.name = name; this.method = method; this.size = size;
    this.compressedSize = compressedSize; this.start = start; this.checksum = checksum;
  }
}

/** Validate ZIP structure first; inflate only requested resources into a bounded buffer. */
export class EpubZip {
  private static crcTable: number[] = [];
  static readonly maxEntryBytes: number = 64 * 1024 * 1024;
  static readonly maxExpandedBytes: number = 512 * 1024 * 1024;
  static readonly maxEntries: number = 20000;

  /** Reads a ZIP64 64-bit integer; returns -1 when it cannot fit a safe JS integer. */
  private static uint64(data: DataView, offset: number): number {
    const low = data.getUint32(offset, true);
    const high = data.getUint32(offset + 4, true);
    if (high > 0x1FFFFF) { return -1; }
    return high * 4294967296 + low;
  }
  readonly entries: Map<string, EpubZipEntry> = new Map();
  private bytes: ArrayBuffer;
  private texts: Map<string, string> = new Map();
  private verified: Set<string> = new Set();
  private zip: zlib.Zip | undefined = undefined;
  constructor(bytes: ArrayBuffer, maximumEntry: number = EpubZip.maxEntryBytes, maximumExpanded: number = EpubZip.maxExpandedBytes) {
    this.bytes = bytes;
    const data = new DataView(bytes);
    let eocd: number = bytes.byteLength - 22;
    while (eocd >= Math.max(0, bytes.byteLength - 65557)) {
      if (data.getUint32(eocd, true) === 0x06054B50 && eocd + 22 + data.getUint16(eocd + 20, true) === bytes.byteLength) { break; }
      eocd--;
    }
    if (eocd < Math.max(0, bytes.byteLength - 65557)) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
    let count: number = data.getUint16(eocd + 10, true);
    let directorySize: number = data.getUint32(eocd + 12, true);
    let cursor: number = data.getUint32(eocd + 16, true);
    let directoryEnd: number = eocd;
    if (eocd >= 20 && data.getUint32(eocd - 20, true) === 0x07064B50) {
      // ZIP64 end of central directory: large archives store counts and offsets in a 64-bit record.
      const z64 = EpubZip.uint64(data, eocd - 12);
      if (z64 < 0 || z64 + 56 > eocd || data.getUint32(z64, true) !== 0x06064B50) {
        throw new Error('这份 EPUB 文件已损坏，无法打开');
      }
      count = EpubZip.uint64(data, z64 + 32);
      directorySize = EpubZip.uint64(data, z64 + 40);
      cursor = EpubZip.uint64(data, z64 + 48);
      directoryEnd = eocd - 20;
    } else if (data.getUint16(eocd + 4, true) !== 0 || data.getUint16(eocd + 6, true) !== 0 ||
      data.getUint16(eocd + 8, true) !== count) {
      throw new Error('这份 EPUB 文件过大或格式不受支持');
    }
    const directoryStart = cursor;
    if (count <= 0 || count > EpubZip.maxEntries || cursor < 0 || directorySize < 0 || cursor + directorySize !== directoryEnd) {
      throw new Error('这份 EPUB 文件过大或格式不受支持');
    }
    let total: number = 0;
    for (let index: number = 0; index < count; index++) {
      if (cursor + 46 > eocd || data.getUint32(cursor, true) !== 0x02014B50) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      const flags = data.getUint16(cursor + 8, true);
      const method = data.getUint16(cursor + 10, true);
      const checksum = data.getUint32(cursor + 16, true);
      let compressed = data.getUint32(cursor + 20, true);
      let size = data.getUint32(cursor + 24, true);
      const nameLength = data.getUint16(cursor + 28, true);
      const extraLength = data.getUint16(cursor + 30, true);
      const commentLength = data.getUint16(cursor + 32, true);
      let local = data.getUint32(cursor + 42, true);
      if (cursor + 46 + nameLength + extraLength + commentLength > eocd) {
        throw new Error('这份 EPUB 文件已损坏，无法打开');
      }
      const name = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(bytes, cursor + 46, nameLength));
      if (!name || name.startsWith('/') || /[\\:\u0000-\u001f]/.test(name) || name.split('/').some((part: string) => part === '..' || part === '.') || this.entries.has(name)) {
        throw new Error('这份 EPUB 文件已损坏，无法打开');
      }
      if (size === 0xFFFFFFFF || compressed === 0xFFFFFFFF || local === 0xFFFFFFFF) {
        // ZIP64 extended information extra field carries the 64-bit values in a fixed order.
        let extra = cursor + 46 + nameLength;
        const extraEnd = extra + extraLength;
        while (extra + 4 <= extraEnd) {
          const id = data.getUint16(extra, true);
          const length = data.getUint16(extra + 2, true);
          if (extra + 4 + length > extraEnd) { break; }
          if (id === 0x0001) {
            let at = extra + 4;
            if (size === 0xFFFFFFFF && at + 8 <= extra + 4 + length) { size = EpubZip.uint64(data, at); at += 8; }
            if (compressed === 0xFFFFFFFF && at + 8 <= extra + 4 + length) { compressed = EpubZip.uint64(data, at); at += 8; }
            if (local === 0xFFFFFFFF && at + 8 <= extra + 4 + length) { local = EpubZip.uint64(data, at); at += 8; }
            break;
          }
          extra += 4 + length;
        }
        if (size < 0 || compressed < 0 || local < 0) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      }
      if (local + 30 > directoryStart) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      if ((flags & 0x2041) !== 0 || (method !== 0 && method !== 8)) { throw new Error('暂不支持已加密的 EPUB 文件'); }
      total += size;
      if (size > maximumEntry || total > maximumExpanded) { throw new Error('这份 EPUB 文件过大或格式不受支持'); }
      if (data.getUint32(local, true) !== 0x04034B50 || data.getUint16(local + 6, true) !== flags || data.getUint16(local + 8, true) !== method) {
        throw new Error('这份 EPUB 文件已损坏，无法打开');
      }
      const localNameLength = data.getUint16(local + 26, true);
      const start = local + 30 + localNameLength + data.getUint16(local + 28, true);
      if (start + compressed > directoryStart || localNameLength !== nameLength ||
        util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(bytes, local + 30, localNameLength)) !== name ||
        (method === 0 && size !== compressed)) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      this.entries.set(name, new EpubZipEntry(name, method, size, compressed, start, checksum));
      cursor += 46 + nameLength + extraLength + commentLength;
    }
    if (cursor !== eocd) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
  }

  static crc32(bytes: Uint8Array): number {
    if (EpubZip.crcTable.length === 0) {
      for (let index: number = 0; index < 256; index++) {
        let value: number = index;
        for (let bit: number = 0; bit < 8; bit++) { value = (value >>> 1) ^ ((value & 1) ? 0xEDB88320 : 0); }
        EpubZip.crcTable.push(value >>> 0);
      }
    }
    let crc: number = 0xFFFFFFFF;
    for (let index = 0; index < bytes.length; index++) {
      crc = (crc >>> 8) ^ EpubZip.crcTable[(crc ^ bytes[index]) & 0xFF];
    }
    return (crc ^ 0xFFFFFFFF) >>> 0;
  }

  async read(name: string): Promise<ArrayBuffer> {
    const entry = this.entries.get(name);
    if (!entry) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
    const input = this.bytes.slice(entry.start, entry.start + entry.compressedSize);
    let result: ArrayBuffer = input;
    if (entry.method === 8) {
      // Reuse one native zlib instance across entries instead of creating it per XHTML file.
      if (!this.zip) { this.zip = await zlib.createZip(); }
      const zip = this.zip;
      const output = new ArrayBuffer(entry.size + 1);
      const stream: zlib.ZStream = { nextIn: input, availableIn: input.byteLength,
        nextOut: output, availableOut: output.byteLength };
      const initialized = await zip.inflateInit2(stream, -15);
      if (initialized !== zlib.ReturnStatus.OK) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      try {
        const status = await zip.inflate(stream, zlib.CompressFlushMode.FINISH);
        // Native zlib owns the counters; the input ZStream object is not updated in place.
        const state = await zip.getZStream();
        if (status !== zlib.ReturnStatus.STREAM_END || state.totalOut !== entry.size || state.totalIn !== input.byteLength) {
          throw new Error('这份 EPUB 文件已损坏，无法打开');
        }
        result = output.slice(0, entry.size);
      } finally { await zip.inflateEnd(stream); }
    }
    if (!this.verified.has(name)) {
      if (EpubZip.crc32(new Uint8Array(result)) !== entry.checksum) { throw new Error('这份 EPUB 文件已损坏，无法打开'); }
      this.verified.add(name);
    }
    return result;
  }

  async text(name: string): Promise<string> {
    const cached = this.texts.get(name);
    if (cached !== undefined) { return cached; }
    const bytes = new Uint8Array(await this.read(name));
    let encoding: string = 'utf-8';
    if (bytes[0] === 0xFF && bytes[1] === 0xFE) { encoding = 'utf-16le'; }
    else if (bytes[0] === 0xFE && bytes[1] === 0xFF) { encoding = 'utf-16be'; }
    const text = util.TextDecoder.create(encoding, { fatal: true }).decodeToString(bytes)
      .replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n');
    if (this.texts.size < 256) { this.texts.set(name, text); }
    return text;
  }
}
