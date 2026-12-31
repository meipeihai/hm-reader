import { util } from '@kit.ArkTS';
import { EpubAssets } from '../../core/library/EpubAssets';
import { EpubXml } from '../../core/library/EpubXml';

const FIXED_PAGE_BYTES: number = 40 * 1024 * 1024;

/**
 * Compiles one fixed-layout XHTML page into a self-contained offline document:
 * stylesheets are inlined, local images/fonts become data URIs, scripts/events are stripped
 * and network URLs are neutralized. Web renders the result with JavaScript and network off.
 */
export class ReaderFixedHtml {
  /** Data URIs shared by all fixed pages of the open book (fonts stay encoded once, not per page). */
  private static sharedUris: Map<string, string> = new Map();
  private static sharedBytes: number = 0;
  private static sharedArchive: string = '';
  private static readonly MAX_SHARED_BYTES: number = 24 * 1024 * 1024;
  private readonly page: string;
  private readonly cache: Map<string, string> = new Map();
  private added: number = 0;

  private constructor(page: string) { this.page = page; }

  static build(page: string): Promise<string> {
    return new ReaderFixedHtml(page).compile();
  }

  /** Wraps compiled markup with the exact CSS-pixel viewport and zoom-to-fit scale. */
  static frame(html: string, width: number, height: number, scale: number): string {
    const head = `<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">` +
      `<style id="__dg_fixed_scale">html{width:${width}px!important;height:${height}px!important;` +
      `overflow:hidden!important;zoom:${scale};}body{margin:0!important;padding:0!important;` +
      `width:${width}px!important;height:${height}px!important;overflow:hidden!important;}</style>`;
    const selectionBridge = `<script>document.addEventListener('selectionchange',function(){` +
      `var s=window.getSelection();var t=s?s.toString().trim():'';` +
      `if(t&&window.duskNative&&window.duskNative.onSelection){window.duskNative.onSelection(t.slice(0,240));}});` +
      `</script>`;
    if (/<\/head>/i.test(html)) { return html.replace(/<\/head>/i, head + selectionBridge + '</head>'); }
    return head + selectionBridge + html;
  }

  private async compile(): Promise<string> {
    let html = await EpubAssets.readText(this.page);
    html = html.replace(/<script\b[^>]*>[\s\S]*?<\/script\s*>/gi, '')
      .replace(/<script\b[^>]*\/>/gi, '')
      .replace(/\s+on[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)/gi, '')
      .replace(/<meta\b[^>]*http-equiv\s*=\s*["']?refresh["']?[^>]*>/gi, '');
    html = await this.inlineLinks(html);
    html = await this.rewriteStyles(html);
    html = await this.rewriteTags(html);
    const base = '<style id="__dg_fixed_base">html,body{margin:0!important;padding:0!important;}</style>';
    return /<\/head>/i.test(html) ? html.replace(/<\/head>/i, base + '</head>') : base + html;
  }

  private static attribute(attrs: string, name: string): string {
    const pattern = new RegExp(`(?:^|\\s)${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>]+))`, 'i');
    const match = pattern.exec(attrs);
    if (!match) { return ''; }
    return match[1] ?? match[2] ?? match[3] ?? '';
  }

  private async inlineLinks(html: string): Promise<string> {
    const pattern: RegExp = /<link\b([^>]*)>/gi;
    let result = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(html)) !== null) {
      result += html.slice(cursor, match.index);
      cursor = pattern.lastIndex;
      const attrs = match[1];
      const rel = ReaderFixedHtml.attribute(attrs, 'rel').toLowerCase();
      const href = ReaderFixedHtml.attribute(attrs, 'href');
      if (rel.split(/\s+/).indexOf('stylesheet') < 0 || !href) { continue; }
      try {
        const path = EpubXml.path(this.page, href);
        if (!(await EpubAssets.entryExists(path))) { continue; }
        const css = await EpubAssets.readText(path);
        result += `<style>${await this.cssUrls(css, path, 0)}</style>`;
      } catch (_error) { /* Broken optional stylesheet is omitted. */ }
    }
    return result + html.slice(cursor);
  }

  private async rewriteStyles(html: string): Promise<string> {
    const pattern: RegExp = /<style\b([^>]*)>([\s\S]*?)<\/style\s*>/gi;
    let result = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(html)) !== null) {
      result += html.slice(cursor, match.index);
      cursor = pattern.lastIndex;
      result += `<style${match[1]}>${await this.cssUrls(match[2], this.page, 0)}</style>`;
    }
    return result + html.slice(cursor);
  }

  private async cssUrls(css: string, basePath: string, depth: number): Promise<string> {
    let source = css.replace(/<\/style/gi, '<\\/style');
    if (depth <= 3) {
      const importPattern: RegExp = /@import\s+(?:url\(\s*)?['"]?([^'")\s;]+)['"]?\s*\)?[^;]*;/gi;
      let combined = '';
      let cursor = 0;
      let match: RegExpExecArray | null;
      while ((match = importPattern.exec(source)) !== null) {
        combined += source.slice(cursor, match.index);
        cursor = importPattern.lastIndex;
        const href = match[1];
        if (/^[a-z][\w+.-]*:/i.test(href) || href.startsWith('//')) { continue; }
        try {
          const path = EpubXml.path(basePath, href);
          if (await EpubAssets.entryExists(path)) {
            combined += await this.cssUrls(await EpubAssets.readText(path), path, depth + 1);
          }
        } catch (_error) { /* Ignore malformed imports. */ }
      }
      source = combined + source.slice(cursor);
    }
    const urlPattern: RegExp = /url\(\s*(['"]?)([^'")]+)\1\s*\)/gi;
    let output = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = urlPattern.exec(source)) !== null) {
      output += source.slice(cursor, match.index);
      cursor = urlPattern.lastIndex;
      const raw = match[2].trim();
      let replacement = raw;
      if (!/^data:/i.test(raw) && !raw.startsWith('#')) {
        if (/^[a-z][a-z\d+.-]*:/i.test(raw) || raw.startsWith('//')) {
          replacement = 'data:,';
        } else {
          try { replacement = await this.dataUri(EpubXml.path(basePath, raw)); }
          catch (_error) { replacement = 'data:,'; }
        }
      }
      output += `url("${replacement}")`;
    }
    return output + source.slice(cursor);
  }

  private async rewriteTags(html: string): Promise<string> {
    const pattern: RegExp = /<([a-zA-Z][\w:-]*)(\s[^<>]*?)?(\/?)>/g;
    let result = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(html)) !== null) {
      result += html.slice(cursor, match.index);
      cursor = pattern.lastIndex;
      const name = match[1].toLowerCase();
      const attrs = match[2] ?? '';
      const close = match[3] ?? '';
      if (name === 'style' || name === 'script' || name === 'link') { result += match[0]; continue; }
      let rewritten = await this.rewriteStyleAttribute(attrs);
      if (['img', 'image', 'source', 'video', 'audio'].indexOf(name) >= 0) {
        rewritten = await this.rewriteResourceAttributes(rewritten);
      }
      if (name === 'a') { rewritten = this.rewriteAnchor(rewritten); }
      result += `<${match[1]}${rewritten}${close}>`;
    }
    return result + html.slice(cursor);
  }

  /** Rewrites anchors to an offline scheme intercepted by the native fixed-page surface. */
  private rewriteAnchor(attrs: string): string {
    const pattern: RegExp = /(\shref\s*=\s*)(["'])([^"']*)\2/gi;
    let output = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(attrs)) !== null) {
      output += attrs.slice(cursor, match.index);
      cursor = pattern.lastIndex;
      const raw = match[3].trim();
      let replacement = 'dglink://external';
      if (raw && raw.startsWith('#')) {
        replacement = raw;
      } else if (raw && !/^[a-z][a-z\d+.-]*:/i.test(raw) && !raw.startsWith('//')) {
        try {
          const resolved = EpubXml.path(this.page, raw);
          const hash = resolved.indexOf('#');
          const path = hash >= 0 ? resolved.slice(0, hash) : resolved;
          const frag = hash >= 0 ? resolved.slice(hash + 1) : '';
          replacement = `dglink://page?path=${encodeURIComponent(path)}&frag=${encodeURIComponent(frag)}`;
        } catch (_error) { replacement = 'dglink://external'; }
      }
      output += `${match[1]}${match[2]}${replacement}${match[2]}`;
    }
    return output + attrs.slice(cursor);
  }

  private async rewriteStyleAttribute(attrs: string): Promise<string> {
    const pattern: RegExp = /(\sstyle\s*=\s*)(["'])([^"']*)\2/gi;
    let result = '';
    let cursor = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(attrs)) !== null) {
      result += attrs.slice(cursor, match.index);
      cursor = pattern.lastIndex;
      result += `${match[1]}${match[2]}${await this.cssUrls(match[3], this.page, 3)}${match[2]}`;
    }
    return result + attrs.slice(cursor);
  }

  private async rewriteResourceAttributes(attrs: string): Promise<string> {
    let result = attrs;
    for (const name of ['src', 'xlink:href', 'href', 'poster']) {
      const pattern = new RegExp(`(\\s${name}\\s*=\\s*)(["'])([^"']*)\\2`, 'gi');
      let output = '';
      let cursor = 0;
      let match: RegExpExecArray | null;
      while ((match = pattern.exec(result)) !== null) {
        output += result.slice(cursor, match.index);
        cursor = pattern.lastIndex;
        const raw = match[3].trim();
        let replacement = raw;
        if (raw && !raw.startsWith('#') && !/^data:/i.test(raw)) {
          if (/^[a-z][a-z\d+.-]*:/i.test(raw) || raw.startsWith('//')) { replacement = 'data:,'; }
          else {
            try { replacement = await this.dataUri(EpubXml.path(this.page, raw)); }
            catch (_error) { replacement = 'data:,'; }
          }
        }
        output += `${match[1]}${match[2]}${replacement}${match[2]}`;
      }
      result = output + result.slice(cursor);
    }
    return result;
  }

  private static mimeFor(path: string): string {
    const extension = /\.([a-z0-9]+)$/i.exec(path)?.[1]?.toLowerCase() ?? '';
    if (extension === 'png') { return 'image/png'; }
    if (extension === 'jpg' || extension === 'jpeg') { return 'image/jpeg'; }
    if (extension === 'gif') { return 'image/gif'; }
    if (extension === 'webp') { return 'image/webp'; }
    if (extension === 'bmp') { return 'image/bmp'; }
    if (extension === 'svg') { return 'image/svg+xml'; }
    if (extension === 'ttf') { return 'font/ttf'; }
    if (extension === 'otf') { return 'font/otf'; }
    if (extension === 'ttc') { return 'font/collection'; }
    if (extension === 'woff') { return 'font/woff'; }
    if (extension === 'woff2') { return 'font/woff2'; }
    if (extension === 'css') { return 'text/css'; }
    return 'application/octet-stream';
  }

  private static isFont(path: string): boolean {
    return /\.(ttf|otf|ttc|woff2?)$/i.test(path);
  }

  private async dataUri(path: string): Promise<string> {
    const cached = this.cache.get(path);
    if (cached) { return cached; }
    if (!(await EpubAssets.entryExists(path))) { return 'data:,'; }
    const archive = EpubAssets.sessionKey();
    const sharedKey = `${archive}|${path}`;
    if (ReaderFixedHtml.sharedArchive !== archive) {
      ReaderFixedHtml.sharedUris.clear();
      ReaderFixedHtml.sharedBytes = 0;
      ReaderFixedHtml.sharedArchive = archive;
    }
    const shared = ReaderFixedHtml.sharedUris.get(sharedKey);
    if (shared) {
      this.cache.set(path, shared);
      return shared;
    }
    const data = ReaderFixedHtml.isFont(path) ? await EpubAssets.readResource(path) : await EpubAssets.readEntry(path);
    this.added += data.byteLength;
    if (this.added > FIXED_PAGE_BYTES) { throw new Error('固定版式页面资源过大，请切换为滚动模式阅读'); }
    const base64 = new util.Base64Helper().encodeToStringSync(new Uint8Array(data));
    const uri = `data:${ReaderFixedHtml.mimeFor(path)};base64,${base64}`;
    if (ReaderFixedHtml.sharedBytes + uri.length <= ReaderFixedHtml.MAX_SHARED_BYTES) {
      ReaderFixedHtml.sharedUris.set(sharedKey, uri);
      ReaderFixedHtml.sharedBytes += uri.length;
    }
    this.cache.set(path, uri);
    return uri;
  }
}
