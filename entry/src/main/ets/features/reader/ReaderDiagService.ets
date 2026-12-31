import { common } from '@kit.AbilityKit';
import { display, UIContext } from '@kit.ArkUI';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { FontStore } from '../../core/fonts/FontStore';
import { LocalFiles } from '../../core/files/LocalFiles';
import { ReaderMode } from '../../core/library/ReaderMode';
import { AppearanceStore } from '../../core/theme/AppearanceStore';
import { ReaderDiagState } from './ReaderDiagState';
import { ReaderDiagBook, ReaderDiagDisplay, ReaderDiagFormat, ReaderDiagLayout, ReaderDiagReport,
  ReaderDiagSystem, ReaderDiagTuner } from './ReaderDiagReport';
import { ReaderPageTuner } from './ReaderPageTuner';
import { ReaderSession } from './ReaderSession';
import { ReaderViewModel } from './ReaderViewModel';

export interface ReaderDiagExportResult {
  report: ReaderDiagReport;
  text: string;
  path: string;
  message: string;
}

/**
 * Collects the layout snapshot shown in the reader's diagnostics tab. It never includes book
 * text beyond one short anchor around the current reading position.
 */
export class ReaderDiagService {
  private static readonly maxFiles: number = 5;

  static activeFontFamily(vm: ReaderSession, appearance: AppearanceStore, fonts: FontStore): string {
    const view = vm as ReaderViewModel;
    const isEpub = view.book?.fileName.toLowerCase().endsWith('.epub') === true;
    const epubFont = isEpub ? appearance.epubFontFamily.trim() : '';
    if (epubFont.length > 0) { return `${epubFont},${fonts.familyFor(fonts.readerFontId)}`; }
    const embedded = isEpub ? vm.document?.embeddedFonts[0] : undefined;
    return embedded ? `${embedded.familyName},${fonts.familyFor(fonts.readerFontId)}` :
      fonts.familyFor(fonts.readerFontId);
  }

  static collect(vm: ReaderSession, appearance: AppearanceStore, fonts: FontStore): ReaderDiagReport {
    const view = vm as ReaderViewModel;
    const book = view.book;
    const document = vm.document;
    const geometry = ReaderDiagState.geometry();
    const mode = vm.turnMode === ReaderMode.Scroll ? 'scroll' : view.fixedLayout() ? 'fixed' :
      geometry?.mode ?? 'single';
    let anchor = '';
    if (document) {
      const paragraph = document.paragraphs[document.paragraphAt(vm.readOffset)];
      if (paragraph) {
        anchor = ReaderDiagFormat.anchor(paragraph.text, vm.readOffset - paragraph.offset);
      }
    }
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const round = (value: number): number => Math.round(value * 10) / 10;
    const diagDisplay: ReaderDiagDisplay = { wPx: screen.width, hPx: screen.height, density,
      wVp: round(screen.width / density), hVp: round(screen.height / density) };
    const system: ReaderDiagSystem = { os: deviceInfo.osFullName, api: deviceInfo.sdkApiVersion,
      model: deviceInfo.productModel };
    const diagBook: ReaderDiagBook = { id: book?.id ?? '', title: book?.title ?? '',
      chapter: vm.chapterTitle, chapterIndex: vm.chapterIndex, readOffset: vm.readOffset,
      page: vm.pageNumber, pageCount: vm.pageCount, percentage: vm.percentage, anchor };
    const layout: ReaderDiagLayout = {
      mode,
      fontSize: vm.fontSize,
      fontFamily: ReaderDiagService.activeFontFamily(vm, appearance, fonts),
      lineHeight: vm.layout.lineHeight,
      letterSpacing: vm.layout.letterSpacing,
      fontWeight: vm.layout.fontWeight,
      paragraphIndent: vm.layout.paragraphIndent,
      justify: vm.layout.textJustify > 0 ? 1 : 0,
      paragraphGap: vm.layout.paragraphGap,
      hMargin: vm.layout.horizontalMargin,
      topMargin: vm.layout.topMargin,
      bottomMargin: vm.layout.bottomMargin,
      pageWidth: geometry?.pageWidth ?? 0,
      viewportHeight: geometry?.viewportHeight ?? 0,
      contentWidth: geometry?.contentWidth ?? 0,
      budget: geometry?.budget ?? 0,
      adjust: geometry?.adjust ?? 0
    };
    const key = geometry?.baseKey ?? '';
    const tuner: ReaderDiagTuner = { key, tuned: key.length > 0 ? ReaderPageTuner.cached(key) : 0,
      history: ReaderPageTuner.history() };
    return { schema: ReaderDiagFormat.schema, at: new Date().toISOString(), mode, display: diagDisplay,
      system, book: diagBook, layout, tuner };
  }

  private static stamp(now: Date = new Date()): string {
    const pad = (value: number): string => `${value}`.padStart(2, '0');
    return `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}-` +
      `${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  }

  private static prune(dir: string): void {
    try {
      const names: string[] = fs.listFileSync(dir)
        .filter((name: string): boolean => name.startsWith('reader-diag-') && name.endsWith('.json'));
      names.sort();
      while (names.length > ReaderDiagService.maxFiles) {
        const oldest = names.shift();
        if (oldest !== undefined) { fs.unlinkSync(`${dir}/${oldest}`); }
      }
    } catch (_error) { return; }
  }

  static async copy(text: string): Promise<void> {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await pasteboard.getSystemPasteboard().setData(data);
  }

  static async save(ui: UIContext, text: string): Promise<string> {
    const context = ui.getHostContext() as common.UIAbilityContext;
    const dir = context.filesDir;
    const path = `${dir}/reader-diag-${ReaderDiagService.stamp()}.json`;
    await LocalFiles.write(path, LocalFiles.encode(text), true);
    ReaderDiagService.prune(dir);
    return path;
  }

  static async exportReport(ui: UIContext, vm: ReaderSession, appearance: AppearanceStore,
    fonts: FontStore): Promise<ReaderDiagExportResult> {
    const report = ReaderDiagService.collect(vm, appearance, fonts);
    const text = ReaderDiagFormat.serialize(report);
    await ReaderDiagService.copy(text);
    const bytes = LocalFiles.encode(text).byteLength;
    const size = bytes >= 1024 ? `${Math.round(bytes / 1024 * 10) / 10} KB` : `${bytes} B`;
    let path = '';
    try {
      path = await ReaderDiagService.save(ui, text);
    } catch (_error) {
      path = '';
    }
    const message = path.length > 0 ?
      `已复制到剪贴板并保存 ${size} 的诊断文件：${path}` :
      `已复制到剪贴板（${size}），保存文件失败，可直接粘贴文本`;
    return { report, text, path, message };
  }
}
