import { ReaderFragment, ReaderLeaf } from './ReaderModel';

/** One paginated page measured against the paginator budget. */
export interface ReaderAuditPage {
  index: number;
  offset: number;
  blocks: number;
  chars: number;
  used: number;
  slack: number;
  slackLines: number;
  lastKind: string;
  nextKind: string;
  flagged: boolean;
}

export interface ReaderAuditSummary {
  pages: ReaderAuditPage[];
  pageCount: number;
  flagged: number;
  blocked: number;
  maxSlackLines: number;
}

/**
 * Static pagination audit: re-walks the leaves the paginator already produced and reports how
 * much of every page box each one fills. It cannot see native paint error (ReaderPageTuner
 * handles that live), but it exposes pages that break early and leave a large bottom gap, and
 * whether an unsplittable block (table row, image, rule, cover) caused the early break.
 */
export class ReaderPageAudit {
  static kind(fragment: ReaderFragment): string {
    if (fragment.cover) { return 'cover'; }
    if (fragment.image.length > 0) { return 'image'; }
    if (fragment.rule) { return 'rule'; }
    if (fragment.cells.length > 0) { return 'table'; }
    if (fragment.heading) { return 'heading'; }
    if (fragment.quote) { return 'quote'; }
    if (fragment.listMarker.length > 0 || fragment.listLevel > 0) { return 'list'; }
    return 'text';
  }

  /** Blocks that never split across pages; a page ending before one of them may legitimately keep slack. */
  static isRigid(kind: string): boolean {
    return kind === 'cover' || kind === 'image' || kind === 'rule' || kind === 'table';
  }

  static kindLabel(kind: string): string {
    if (kind === 'cover') { return '封面'; }
    if (kind === 'image') { return '图片'; }
    if (kind === 'rule') { return '分隔线'; }
    if (kind === 'table') { return '表格'; }
    if (kind === 'heading') { return '标题'; }
    if (kind === 'quote') { return '引用'; }
    if (kind === 'list') { return '列表'; }
    if (kind === 'text') { return '正文'; }
    return '章末';
  }

  /** Height a leaf consumes: block heights plus the paragraph gaps the paginator charged. */
  static usedHeight(leaf: ReaderLeaf, paragraphGap: number): number {
    let used = 0;
    const fragments = leaf.fragments;
    for (let index = 0; index < fragments.length; index++) {
      const fragment = fragments[index];
      used += fragment.height + fragment.top + fragment.bottom;
      if (index > 0) { used += paragraphGap; }
    }
    return used;
  }

  static inspect(leaves: ReaderLeaf[], budget: number, line: number, paragraphGap: number): ReaderAuditSummary {
    const pages: ReaderAuditPage[] = [];
    let flagged = 0;
    let blocked = 0;
    let maxSlackLines = 0;
    for (let index = 0; index < leaves.length; index++) {
      const leaf = leaves[index];
      const fragments = leaf.fragments;
      const last = fragments[fragments.length - 1];
      const next = index + 1 < leaves.length ? leaves[index + 1] : undefined;
      const used = ReaderPageAudit.usedHeight(leaf, paragraphGap);
      const slack = Math.max(0, budget - used);
      const slackLines = line > 0 ? Math.round(slack / line * 10) / 10 : 0;
      const nextKind = next && next.fragments.length > 0 ? ReaderPageAudit.kind(next.fragments[0]) : '';
      const hasNext = next !== undefined;
      const hasSlack = hasNext && slack > line * 1.15;
      let chars = 0;
      for (const fragment of fragments) { chars += fragment.text.length; }
      if (hasSlack) {
        flagged++;
        if (ReaderPageAudit.isRigid(nextKind)) { blocked++; }
      }
      maxSlackLines = Math.max(maxSlackLines, slackLines);
      pages.push({ index: leaf.pageIndex, offset: leaf.offset, blocks: fragments.length, chars, used,
        slack, slackLines, lastKind: last ? ReaderPageAudit.kind(last) : '', nextKind, flagged: hasSlack });
    }
    return { pages, pageCount: pages.length, flagged, blocked, maxSlackLines };
  }

  static format(summary: ReaderAuditSummary, title: string, budget: number, line: number,
    includeFill: boolean = true): string[] {
    const lines: string[] = [];
    const round = (value: number): number => Math.round(value * 10) / 10;
    lines.push(`${title} · ${summary.pageCount} 页 · 页高 ${round(budget)}vp · 行高 ${round(line)}vp`);
    if (summary.pageCount === 0) {
      lines.push('本章没有可排版的页面。');
      return lines;
    }
    if (summary.flagged === 0) {
      lines.push(`未发现底部留白超过 1.15 行的页面（最大留白 ${summary.maxSlackLines} 行）。`);
    } else {
      lines.push(`底部留白超过 1.15 行：${summary.flagged} 页，其中 ${summary.blocked} 页的下一块为表格/图片/分隔线/封面。`);
    }
    for (const page of summary.pages) {
      if (!page.flagged) { continue; }
      const rigid = ReaderPageAudit.isRigid(page.nextKind) ? '（整块，不可拆分）' : '';
      lines.push(`第 ${page.index + 1} 页 · 留白 ${page.slackLines} 行 · 下一块为${ReaderPageAudit.kindLabel(page.nextKind)}${rigid} · 偏移 ${page.offset}`);
    }
    if (includeFill) {
      const fill = summary.pages.map((page: ReaderAuditPage): string =>
        `${page.index + 1}:${budget > 0 ? Math.round(page.used / budget * 100) : 0}%`).join(' ');
      lines.push(`各页填充率：${fill}`);
    }
    return lines;
  }
}
