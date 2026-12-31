/** Font container helpers for EPUB: obfuscation removal, collection/WOFF1 unpacking and SHA-1. */
export class EpubFonts {
  static readonly IDPF_OBFUSCATION: string = 'http://www.idpf.org/2008/embedding';
  static readonly ADOBE_OBFUSCATION: string = 'http://ns.adobe.com/pdf/enc#RC';

  private static utf8(value: string): Uint8Array {
    const bytes: number[] = [];
    for (let index = 0; index < value.length; index++) {
      let code = value.charCodeAt(index);
      if (code >= 0xD800 && code <= 0xDBFF && index + 1 < value.length) {
        const low = value.charCodeAt(index + 1);
        if (low >= 0xDC00 && low <= 0xDFFF) {
          code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
          index++;
        }
      }
      if (code < 0x80) { bytes.push(code); }
      else if (code < 0x800) { bytes.push(0xC0 | (code >> 6), 0x80 | (code & 0x3F)); }
      else if (code < 0x10000) { bytes.push(0xE0 | (code >> 12), 0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F)); }
      else {
        bytes.push(0xF0 | (code >> 18), 0x80 | ((code >> 12) & 0x3F), 0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F));
      }
    }
    return new Uint8Array(bytes);
  }

  private static rotl(value: number, bits: number): number {
    return ((value << bits) | (value >>> (32 - bits))) >>> 0;
  }

  /** Compact SHA-1 used for IDPF font obfuscation keys (no platform crypto dependency). */
  static sha1(data: Uint8Array): Uint8Array {
    const length = data.length;
    const padded = new Uint8Array((((length + 8) >> 6) + 1) << 6);
    padded.set(data);
    padded[length] = 0x80;
    const bits = length * 8;
    const view = new DataView(padded.buffer);
    view.setUint32(padded.length - 8, Math.floor(bits / 4294967296), false);
    view.setUint32(padded.length - 4, bits >>> 0, false);
    let h0 = 0x67452301, h1 = 0xEFCDAB89, h2 = 0x98BADCFE, h3 = 0x10325476, h4 = 0xC3D2E1F0;
    const words = new Uint32Array(80);
    for (let offset = 0; offset < padded.length; offset += 64) {
      for (let i = 0; i < 16; i++) { words[i] = view.getUint32(offset + i * 4, false); }
      for (let i = 16; i < 80; i++) { words[i] = EpubFonts.rotl(words[i - 3] ^ words[i - 8] ^ words[i - 14] ^ words[i - 16], 1); }
      let a = h0, b = h1, c = h2, d = h3, e = h4;
      for (let i = 0; i < 80; i++) {
        let f = 0;
        let k = 0;
        if (i < 20) { f = (b & c) | ((~b) & d); k = 0x5A827999; }
        else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
        else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
        else { f = b ^ c ^ d; k = 0xCA62C1D6; }
        const temp = (EpubFonts.rotl(a, 5) + f + e + k + words[i]) >>> 0;
        e = d; d = c; c = EpubFonts.rotl(b, 30); b = a; a = temp;
      }
      h0 = (h0 + a) >>> 0; h1 = (h1 + b) >>> 0; h2 = (h2 + c) >>> 0;
      h3 = (h3 + d) >>> 0; h4 = (h4 + e) >>> 0;
    }
    const out = new Uint8Array(20);
    const outView = new DataView(out.buffer);
    outView.setUint32(0, h0, false); outView.setUint32(4, h1, false); outView.setUint32(8, h2, false);
    outView.setUint32(12, h3, false); outView.setUint32(16, h4, false);
    return out;
  }

  static isFontObfuscation(algorithm: string): boolean {
    return algorithm === EpubFonts.IDPF_OBFUSCATION || algorithm === EpubFonts.ADOBE_OBFUSCATION;
  }

  private static key(algorithm: string, identifier: string): Uint8Array | undefined {
    if (algorithm === EpubFonts.IDPF_OBFUSCATION) {
      return EpubFonts.sha1(EpubFonts.utf8(identifier.replace(/\s+/g, '')));
    }
    if (algorithm === EpubFonts.ADOBE_OBFUSCATION) {
      const match: RegExpExecArray | null = /([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/i
        .exec(identifier.replace(/^urn:uuid:/i, ''));
      if (!match) { return undefined; }
      const hex = match[1].replace(/-/g, '');
      if (hex.length !== 32) { return undefined; }
      const key = new Uint8Array(16);
      for (let index = 0; index < 16; index++) { key[index] = Number.parseInt(hex.slice(index * 2, index * 2 + 2), 16); }
      return key;
    }
    return undefined;
  }

  /** Reverses EPUB font obfuscation (not DRM); returns the original buffer when not applicable. */
  static deobfuscate(buffer: ArrayBuffer, algorithm: string, identifier: string): ArrayBuffer {
    const key = EpubFonts.key(algorithm, identifier);
    if (!key || key.length === 0) { return buffer; }
    const limit = algorithm === EpubFonts.IDPF_OBFUSCATION ? 1040 : 1024;
    const copy = new Uint8Array(buffer.slice(0));
    const count = Math.min(limit, copy.length);
    for (let index = 0; index < count; index++) { copy[index] ^= key[index % key.length]; }
    return copy.buffer;
  }

  static signature(data: ArrayBuffer): string {
    if (data.byteLength < 4) { return ''; }
    const view = new DataView(data);
    return String.fromCharCode(view.getUint8(0), view.getUint8(1), view.getUint8(2), view.getUint8(3));
  }

  static isSfnt(data: ArrayBuffer): boolean {
    if (data.byteLength < 12) { return false; }
    const magic = new DataView(data).getUint32(0, false);
    return magic === 0x00010000 || magic === 0x4F54544F;
  }

  private static sfntExtension(data: ArrayBuffer): string {
    if (data.byteLength < 4) { return 'ttf'; }
    const magic = new DataView(data).getUint32(0, false);
    return magic === 0x4F54544F ? 'otf' : 'ttf';
  }

  /** Builds a standalone SFNT from table records copied out of a TTC or WOFF container. */
  private static assemble(flavor: number, tables: EpubSfntTable[]): ArrayBuffer {
    tables.sort((left: EpubSfntTable, right: EpubSfntTable) => left.tag - right.tag);
    const count = tables.length;
    let entrySelector = 0;
    let power = 1;
    while (power * 2 <= count) { power *= 2; entrySelector++; }
    const searchRange = power * 16;
    const rangeShift = count * 16 - searchRange;
    let offset = 12 + count * 16;
    const offsets: number[] = [];
    for (const table of tables) {
      offsets.push(offset);
      offset += (table.data.length + 3) & ~3;
    }
    const output = new ArrayBuffer(offset);
    const view = new DataView(output);
    const bytes = new Uint8Array(output);
    view.setUint32(0, flavor >>> 0, false);
    view.setUint16(4, count, false);
    view.setUint16(6, searchRange, false);
    view.setUint16(8, entrySelector, false);
    view.setUint16(10, rangeShift, false);
    for (let index = 0; index < count; index++) {
      const record = 12 + index * 16;
      view.setUint32(record, tables[index].tag >>> 0, false);
      view.setUint32(record + 4, tables[index].checksum >>> 0, false);
      view.setUint32(record + 8, offsets[index], false);
      view.setUint32(record + 12, tables[index].data.length, false);
      bytes.set(tables[index].data, offsets[index]);
    }
    return output;
  }

  /** Extracts the first face from a TrueType Collection into a standalone SFNT. */
  static fromCollection(data: ArrayBuffer): ArrayBuffer | undefined {
    if (EpubFonts.signature(data) !== 'ttcf' || data.byteLength < 16) { return undefined; }
    const view = new DataView(data);
    const count = view.getUint32(8, false);
    if (count === 0 || count > 256) { return undefined; }
    const base = view.getUint32(12, false);
    if (base + 12 > data.byteLength) { return undefined; }
    const flavor = view.getUint32(base, false);
    const tables = view.getUint16(base + 4, false);
    if (tables === 0 || tables > 256 || base + 12 + tables * 16 > data.byteLength) { return undefined; }
    const records: EpubSfntTable[] = [];
    for (let index = 0; index < tables; index++) {
      const at = base + 12 + index * 16;
      const tag = view.getUint32(at, false);
      const checksum = view.getUint32(at + 4, false);
      const offset = view.getUint32(at + 8, false);
      const length = view.getUint32(at + 12, false);
      if (offset + length > data.byteLength || length > 32 * 1024 * 1024) { return undefined; }
      records.push(new EpubSfntTable(tag, checksum, new Uint8Array(data, offset, length)));
    }
    return EpubFonts.assemble(flavor, records);
  }

  /** Unpacks WOFF 1.0 tables (zlib) into a standalone SFNT; WOFF2 is not decoded here. */
  static async fromWoff(data: ArrayBuffer,
    inflate: (compressed: Uint8Array, expected: number) => Promise<ArrayBuffer>): Promise<ArrayBuffer | undefined> {
    if (EpubFonts.signature(data) !== 'wOFF' || data.byteLength < 44) { return undefined; }
    const view = new DataView(data);
    const flavor = view.getUint32(4, false);
    const count = view.getUint16(12, false);
    if (count === 0 || count > 256 || 44 + count * 20 > data.byteLength) { return undefined; }
    const records: EpubSfntTable[] = [];
    for (let index = 0; index < count; index++) {
      const at = 44 + index * 20;
      const tag = view.getUint32(at, false);
      const offset = view.getUint32(at + 4, false);
      const compressed = view.getUint32(at + 8, false);
      const original = view.getUint32(at + 12, false);
      const checksum = view.getUint32(at + 16, false);
      if (offset + compressed > data.byteLength || original > 32 * 1024 * 1024 || compressed > original) { return undefined; }
      let table: ArrayBuffer;
      if (compressed < original) {
        table = await inflate(new Uint8Array(data, offset, compressed), original);
      } else {
        table = data.slice(offset, offset + original);
      }
      if (table.byteLength !== original) { return undefined; }
      records.push(new EpubSfntTable(tag, checksum, new Uint8Array(table)));
    }
    return EpubFonts.assemble(flavor, records);
  }
}

class EpubSfntTable {
  readonly tag: number;
  readonly checksum: number;
  readonly data: Uint8Array;
  constructor(tag: number, checksum: number, data: Uint8Array) {
    this.tag = tag; this.checksum = checksum; this.data = data;
  }
}
