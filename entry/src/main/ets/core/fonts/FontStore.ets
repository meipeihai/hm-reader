import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { fileIo as fs, fileUri, hash } from '@kit.CoreFileKit';
import { FontCatalog, FontDomain, FontOption } from './FontCatalog';
import { FontValidation } from './FontValidation';
import { TextFontFace } from '../library/TextDocument';

export class FontRecord {
  readonly id: string;
  readonly label: string;
  readonly extension: string;
  readonly sha256: string;
  constructor(id: string, label: string, extension: string, sha256: string) {
    this.id = id; this.label = label; this.extension = extension; this.sha256 = sha256;
  }
}

@ObservedV2
export class FontStore {
  private static instance: FontStore | undefined = undefined;
  static get shared(): FontStore {
    if (!FontStore.instance) { FontStore.instance = new FontStore(); }
    return FontStore.instance;
  }
  @Trace appFontId: string = 'system';
  @Trace readerFontId: string = 'system';
  @Trace records: FontRecord[] = [];
  @Trace busyId: string = '';
  @Trace error: string = '';
  @Trace revision: number = 0;
  private context: common.Context | undefined = undefined;
  private ui: UIContext | undefined = undefined;
  private prefs: preferences.Preferences | undefined = undefined;
  private directory: string = '';
  private embeddedFamilies: Map<string, string> = new Map();
  private embeddedVariants: Map<string, string> = new Map();

  @Computed
  get appFont(): FontOption { return this.option(this.appFontId); }
  @Computed
  get readerFont(): FontOption { return this.option(this.readerFontId); }
  @Computed
  get readerFamily(): string {
    return this.familyFor(this.readerFontId);
  }
  familyFor(id: string): string {
    return `${this.option(id).family},${FontCatalog.systemFamily}`;
  }
  options(domain: FontDomain): FontOption[] {
    return FontCatalog.forDomain(domain).concat(this.records.filter((record: FontRecord) => record.id.startsWith('custom_'))
      .map((record: FontRecord) => new FontOption(record.id, record.label, this.customFamily(record.id), '本地导入 · 离线可用', true)));
  }
  option(id: string): FontOption {
    const preset = FontCatalog.all().find((option: FontOption) => option.id === id);
    if (preset) { return preset; }
    const record = this.records.find((item: FontRecord) => item.id === id);
    return record ? new FontOption(record.id, record.label, this.customFamily(record.id), '本地导入', true) : FontCatalog.system;
  }
  available(id: string): boolean {
    if (id === 'system' || id === 'harmony_os_sans') { return true; }
    if (this.isBuiltin(id)) { return !!this.directory && fs.accessSync(this.builtinPath(id)); }
    return this.records.some((record: FontRecord) => record.id === id);
  }
  private isBuiltin(id: string): boolean {
    return FontCatalog.builtin.some((option: FontOption) => option.id === id);
  }
  private builtinPath(id: string): string { return `${this.directory}/${id}.ttf`; }
  private customFamily(id: string): string { return `DuskGlow_${id}`; }
  private path(record: FontRecord): string { return `${this.directory}/${record.id}.${record.extension}`; }

  /** Copies bundled rawfile typefaces into private storage once, so they register like any local font. */
  private async installBuiltins(): Promise<void> {
    for (const option of FontCatalog.builtin) {
      const destination = this.builtinPath(option.id);
      if (fs.accessSync(destination)) { continue; }
      try {
        if (!this.context?.resourceManager) { continue; }
        const bytes = await this.context.resourceManager.getRawFileContent(FontCatalog.rawfile(option.id));
        const file = await fs.open(destination, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          let written = 0;
          while (written < bytes.byteLength) {
            const count = await fs.write(file.fd, bytes.slice(written));
            if (count <= 0) { throw new Error('内置字体写入失败'); }
            written += count;
          }
          await fs.fsync(file.fd);
        } finally { await fs.close(file); }
      } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
    }
  }

  async initialize(context: common.Context, name: string = 'fonts_v1'): Promise<void> {
    this.context = context;
    this.directory = `${context.filesDir}/${name}`;
    try {
      if (!fs.accessSync(this.directory)) { await fs.mkdir(this.directory); }
      await this.installBuiltins();
      this.prefs = await preferences.getPreferences(context, { name });
      const loaded = JSON.parse(String(await this.prefs.get('records', '[]'))) as FontRecord[];
      const usable: FontRecord[] = [];
      if (!Array.isArray(loaded)) { throw new Error('字体记录无法读取'); }
      for (const record of loaded.slice(0, 32)) {
        if (!/^custom_[a-f0-9]{64}$/.test(record.id) ||
          !/^(ttf|otf)$/.test(record.extension) || !/^[a-f0-9]{64}$/.test(record.sha256) || typeof record.label !== 'string') { continue; }
        try {
          const path = this.path(record);
          const bytes = await this.readBytes(path);
          FontValidation.validate(bytes);
          if ((await hash.hash(path, 'sha256')).toLowerCase() !== record.sha256) { continue; }
          usable.push(record);
        } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
      }
      this.records = usable;
      const appId = String(await this.prefs.get('app_font_id', 'system'));
      const readerId = String(await this.prefs.get('reader_font_id', 'system'));
      this.appFontId = this.available(appId) && this.options(FontDomain.App).some((item: FontOption) => item.id === appId) ? appId : 'system';
      this.readerFontId = this.available(readerId) && this.options(FontDomain.Reader).some((item: FontOption) => item.id === readerId) ? readerId : 'system';
      this.error = this.appFontId !== appId || this.readerFontId !== readerId ? '原字体文件不可用，已恢复系统字体' : '';
    } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); this.error = '字体设置暂时无法读取，已使用系统字体'; }
  }

  /** ApplicationContext.setFont must run after loadContent. Body Text always sets its own family. */
  attachUI(ui: UIContext): void {
    this.ui = ui;
    for (const option of FontCatalog.builtin) {
      const destination = this.builtinPath(option.id);
      if (!fs.accessSync(destination)) { continue; }
      try {
        this.ui.getFont().registerFont({ familyName: option.family, familySrc: `file://${destination}` });
      } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
    }
    for (const record of this.records) { this.register(record); }
    this.applyAppFont(this.appFontId);
    this.revision++;
  }
  private register(record: FontRecord): void {
    if (!this.ui) { throw new Error('字体正在加载，请稍后重试'); }
    this.ui.getFont().registerFont({ familyName: this.option(record.id).family, familySrc: `file://${this.path(record)}` });
  }
  private applyAppFont(id: string): void { this.context?.getApplicationContext().setFont(this.option(id).family); }

  /**
   * Registers typefaces extracted from an EPUB into the same offline font engine used by
   * imported fonts. Missing files or a not-yet-attached UI simply skip that face.
   */
  registerEmbedded(faces: TextFontFace[]): void {
    if (!this.ui) { return; }
    this.embeddedFamilies.clear();
    this.embeddedVariants.clear();
    for (const face of faces.slice(0, 16)) {
      if (!face.familyName || !face.path || !fs.accessSync(face.path)) { continue; }
      try {
        this.ui.getFont().registerFont({ familyName: face.familyName, familySrc: `file://${face.path}` });
        if (!face.family) { continue; }
        const base = face.family.trim().toLowerCase();
        const bold = (face.weight ?? 400) >= 600;
        const italic = face.italic === true;
        this.embeddedVariants.set(`${base}|${bold ? 'b' : 'r'}|${italic ? 'i' : 'n'}`, face.familyName);
        if (!this.embeddedFamilies.has(base) || (!bold && !italic)) {
          this.embeddedFamilies.set(base, face.familyName);
        }
      } catch (error) {
        console.warn('[DuskGlow] embedded font registration skipped: ' + (error as Error).message);
      }
    }
  }

  /** Maps a CSS font-family name to the embedded face matching bold/italic when available. */
  embeddedFamily(name: string, bold: boolean = false, italic: boolean = false): string {
    const base = name.trim().toLowerCase();
    if (!base) { return ''; }
    const regular = this.embeddedVariants.get(`${base}|r|n`) ?? this.embeddedFamilies.get(base) ?? '';
    const exact = this.embeddedVariants.get(`${base}|${bold ? 'b' : 'r'}|${italic ? 'i' : 'n'}`);
    if (exact) { return exact; }
    if (bold) {
      const boldFace = this.embeddedVariants.get(`${base}|b|${italic ? 'i' : 'n'}`);
      if (boldFace) { return boldFace; }
    }
    if (italic) {
      const italicFace = this.embeddedVariants.get(`${base}|${bold ? 'b' : 'r'}|i`);
      if (italicFace) { return italicFace; }
    }
    return regular;
  }

  async select(id: string, domain: FontDomain): Promise<void> {
    if (this.busyId.length > 0) { return; }
    if (!this.options(domain).some((item: FontOption) => item.id === id)) { throw new Error('字体不可用'); }
    this.busyId = id;
    this.error = '';
    try {
      if (!this.available(id)) { throw new Error('字体尚未导入，请先导入本机 TTF 或 OTF 字体'); }
      const previous = domain === FontDomain.App ? this.appFontId : this.readerFontId;
      const key = domain === FontDomain.App ? 'app_font_id' : 'reader_font_id';
      if (domain === FontDomain.App) { this.applyAppFont(id); }
      try {
        if (!this.prefs) { throw new Error('字体设置正在加载，请稍后重试'); }
        await this.prefs.put(key, id);
        await this.prefs.flush();
      } catch (error) {
        if (domain === FontDomain.App) { this.applyAppFont(previous); }
        // Roll back the Preferences memory cache too, so a later flush cannot save a rejected selection.
        try { await this.prefs?.put(key, previous); } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
        throw new Error((error as Error).message || '字体设置暂时无法保存');
      }
      if (domain === FontDomain.App) { this.appFontId = id; } else { this.readerFontId = id; }
      this.revision++;
    } catch (error) {
      this.error = (error as Error).message || '字体切换失败，请重试';
      throw new Error(this.error);
    } finally { this.busyId = ''; }
  }

  private async readBytes(path: string): Promise<ArrayBuffer> {
    const file = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      const size = (await fs.stat(file.fd)).size;
      if (size < 12 || size > FontValidation.maxBytes) { throw new Error('请选择不超过 32 MB 的 TTF 或 OTF 字体'); }
      const buffer = new ArrayBuffer(size);
      let offset = 0;
      while (offset < size) {
        const chunk = new ArrayBuffer(size - offset);
        const count = await fs.read(file.fd, chunk, { offset, length: size - offset });
        if (count <= 0) { throw new Error('字体文件读取失败，请重试'); }
        new Uint8Array(buffer).set(new Uint8Array(chunk, 0, count), offset);
        offset += count;
      }
      return buffer;
    } finally { await fs.close(file); }
  }

  private async acceptFile(source: string, id: string, label: string, extension: string): Promise<void> {
    const bytes = await this.readBytes(source);
    FontValidation.validate(bytes);
    const sha = (await hash.hash(source, 'sha256')).toLowerCase();
    const record = new FontRecord(id, label, extension, sha);
    const destination = this.path(record);
    await fs.copyFile(source, destination);
    const previous = this.records;
    this.records = previous.filter((item: FontRecord) => item.id !== id).concat([record]);
    try {
      this.register(record);
      if (!this.prefs) { throw new Error('字体设置正在加载，请稍后重试'); }
      await this.prefs.put('records', JSON.stringify(this.records));
      await this.prefs.flush();
      this.revision++;
    } catch (error) {
      this.records = previous;
      try { await this.prefs?.put('records', JSON.stringify(previous)); } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
      if (fs.accessSync(destination)) { await fs.unlink(destination); }
      throw new Error((error as Error).message || '字体文件暂时无法保存');
    }
  }

  async importFile(uri: string, domain: FontDomain): Promise<void> {
    if (this.busyId.length > 0) { return; }
    this.busyId = 'import'; this.error = '';
    let id = '';
    let temporary = '';
    try {
      if (!this.context) { throw new Error('字体正在加载，请稍后重试'); }
      let name = new fileUri.FileUri(uri).name;
      try { name = decodeURIComponent(name); } catch (error) { console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message); }
      const extension = /\.(ttf|otf)$/i.exec(name)?.[1]?.toLowerCase();
      if (!extension) { throw new Error('请选择 TTF 或 OTF 字体文件'); }
      const bytes = await this.readBytes(uri);
      FontValidation.validate(bytes);
      // Picker URIs can be opened while authorized, but hash/copy APIs require a private path.
      temporary = `${this.context.cacheDir}/font-import-${Date.now()}.tmp`;
      const file = await fs.open(temporary, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        let written = 0;
        while (written < bytes.byteLength) {
          const count = await fs.write(file.fd, bytes.slice(written));
          if (count <= 0) { throw new Error('字体文件无法保存，请检查剩余空间'); }
          written += count;
        }
        await fs.fsync(file.fd);
      } finally { await fs.close(file); }
      const sha = (await hash.hash(temporary, 'sha256')).toLowerCase();
      id = `custom_${sha}`;
      if (!this.available(id)) {
        if (this.records.filter((record: FontRecord) => record.id.startsWith('custom_')).length >= 16) { throw new Error('最多保存 16 个自定义字体，请先删除不用的字体'); }
        await this.acceptFile(temporary, id, name.replace(/\.(ttf|otf)$/i, '').slice(0, 80), extension);
      }
    } catch (error) {
      this.error = (error as Error).message || '字体导入失败，请重试';
      throw new Error(this.error);
    } finally {
      if (temporary && fs.accessSync(temporary)) { await fs.unlink(temporary); }
      this.busyId = '';
    }
    await this.select(id, domain);
  }

  async removeCustom(id: string): Promise<void> {
    if (this.busyId || !id.startsWith('custom_')) { return; }
    const record = this.records.find((item: FontRecord) => item.id === id);
    if (!record) { return; }
    if (this.appFontId === id) { await this.select('system', FontDomain.App); }
    if (this.readerFontId === id) { await this.select('system', FontDomain.Reader); }
    if (!this.prefs) { throw new Error('字体设置正在加载，请稍后重试'); }
    const remaining = this.records.filter((item: FontRecord) => item.id !== id);
    try {
      await this.prefs.put('records', JSON.stringify(remaining));
      await this.prefs.flush();
    } catch (error) {
      console.warn('[DuskGlow] ignored local failure: ' + (error as Error).message);
      try { await this.prefs.put('records', JSON.stringify(this.records)); } catch (warn) { console.warn('[DuskGlow] ignored local failure: ' + (warn as Error).message); }
      throw new Error('字体删除暂时无法保存，请重试');
    }
    this.records = remaining;
    if (fs.accessSync(this.path(record))) { await fs.unlink(this.path(record)); }
    this.revision++;
  }
}
