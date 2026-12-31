import { EpubXml, EpubXmlNode } from './EpubXml';

export interface EpubFontFace {
  family: string;
  path: string;
  weight?: number;
  italic?: boolean;
}

class EpubAttrSelector {
  readonly name: string;
  readonly op: string;
  readonly value: string;
  readonly insensitive: boolean;
  constructor(name: string, op: string, value: string, insensitive: boolean) {
    this.name = name; this.op = op; this.value = value; this.insensitive = insensitive;
  }
}

class EpubPseudo {
  readonly name: string;
  readonly arg: string;
  readonly inner: EpubSimpleSelector | undefined;
  constructor(name: string, arg: string, inner: EpubSimpleSelector | undefined) {
    this.name = name; this.arg = arg; this.inner = inner;
  }
}

class EpubSimpleSelector {
  tag: string = '';
  id: string = '';
  readonly classes: string[] = [];
  readonly attrs: EpubAttrSelector[] = [];
  readonly pseudos: EpubPseudo[] = [];
}

class EpubSelectorPart {
  readonly combinator: string;
  readonly simple: EpubSimpleSelector;
  constructor(combinator: string, simple: EpubSimpleSelector) {
    this.combinator = combinator; this.simple = simple;
  }
}

/** One author rule with a parsed complex selector and optional `@media` condition. */
class EpubCssRule {
  readonly parts: EpubSelectorPart[];
  readonly specificity: number;
  readonly order: number;
  readonly media: string;
  readonly declarations: Map<string, string>;

  constructor(parts: EpubSelectorPart[], specificity: number, order: number, media: string,
    declarations: Map<string, string>) {
    this.parts = parts; this.specificity = specificity; this.order = order; this.media = media;
    this.declarations = declarations;
  }

  matches(node: EpubXmlNode): boolean {
    if (this.media && !EpubCss.mediaMatches(this.media)) { return false; }
    return EpubCss.matchPart(this.parts, this.parts.length - 1, node);
  }
}

/** Computed inline/paragraph style from the supported CSS subset. */
export class EpubCssStyle {
  bold: boolean = false;
  italic: boolean = false;
  underline: boolean = false;
  sup: boolean = false;
  sub: boolean = false;
  scale: number = 1;
  /** '' | left | center | right | justify */
  align: string = '';
  /** undefined = reader default, 0 = no first-line indent, 2 = two-character indent */
  indent: number | undefined = undefined;
  invisible: boolean = false;
  listStyle: string = '';
  pre: boolean = false;
  /** 'block' | 'inline' | 'inline-block' | ... from CSS display. */
  display: string = '';
  /** 'uppercase' | 'lowercase' | 'capitalize'. */
  textTransform: string = '';
  /** Relative letter-spacing in em. */
  letterSpacing: number = 0;
  /** Line-height multiplier; 0 keeps the reader default. */
  lineHeight: number = 0;
  fontFamily: string = '';
  /** 'break-all' | 'break-word' | 'normal'. */
  wordBreak: string = '';
  position: string = '';
  float: string = '';
  clear: string = '';
  columns: number = 0;
  background: string = '';
  marginTop: number = 0;
  marginRight: number = 0;
  marginBottom: number = 0;
  marginLeft: number = 0;
  paddingTop: number = 0;
  paddingRight: number = 0;
  paddingBottom: number = 0;
  paddingLeft: number = 0;
  borderTop: number = 0;
  borderRight: number = 0;
  borderBottom: number = 0;
  borderLeft: number = 0;

  clone(): EpubCssStyle {
    const copy = new EpubCssStyle();
    copy.bold = this.bold; copy.italic = this.italic; copy.underline = this.underline;
    copy.sup = this.sup; copy.sub = this.sub; copy.scale = this.scale; copy.align = this.align;
    copy.indent = this.indent; copy.invisible = this.invisible; copy.listStyle = this.listStyle; copy.pre = this.pre;
    copy.display = this.display; copy.textTransform = this.textTransform; copy.letterSpacing = this.letterSpacing;
    copy.lineHeight = this.lineHeight; copy.fontFamily = this.fontFamily; copy.wordBreak = this.wordBreak;
    copy.position = this.position; copy.float = this.float; copy.clear = this.clear; copy.columns = this.columns;
    copy.background = this.background;
    copy.marginTop = this.marginTop; copy.marginRight = this.marginRight;
    copy.marginBottom = this.marginBottom; copy.marginLeft = this.marginLeft;
    copy.paddingTop = this.paddingTop; copy.paddingRight = this.paddingRight;
    copy.paddingBottom = this.paddingBottom; copy.paddingLeft = this.paddingLeft;
    copy.borderTop = this.borderTop; copy.borderRight = this.borderRight;
    copy.borderBottom = this.borderBottom; copy.borderLeft = this.borderLeft;
    return copy;
  }

  boxLeft(): number { return this.marginLeft + this.paddingLeft + this.borderLeft; }
  boxRight(): number { return this.marginRight + this.paddingRight + this.borderRight; }
  boxTop(): number { return this.marginTop + this.paddingTop + this.borderTop; }
  boxBottom(): number { return this.marginBottom + this.paddingBottom + this.borderBottom; }
}

/**
 * Deterministic CSS subset used by the reflow engine: complex selectors (descendant/child/sibling,
 * attributes, common structural pseudo-classes), `@media`, `@font-face`, box spacing and the text
 * properties that map onto the native reader. Fixed-layout pages are rendered verbatim by Web.
 */
export class EpubCss {
  static viewportWidth: number = 400;
  static viewportHeight: number = 800;
  private static readonly listTokens: string[] = ['disc', 'circle', 'square', 'decimal', 'decimal-leading-zero',
    'lower-alpha', 'upper-alpha', 'lower-latin', 'upper-latin', 'lower-roman', 'upper-roman'];
  private static readonly genericFamilies: string[] = ['serif', 'sans-serif', 'monospace', 'cursive', 'fantasy',
    'system-ui', 'ui-serif', 'ui-sans-serif', 'ui-monospace'];
  readonly rules: EpubCssRule[] = [];

  /** Copies rules so a per-document `<style>` block cannot leak into the next spine file. */
  static inherit(source: EpubCss): EpubCss {
    const css = new EpubCss();
    for (const rule of source.rules) { css.rules.push(rule); }
    return css;
  }

  parse(cssText: string, basePath: string, faces: EpubFontFace[] = []): void {
    const text = cssText.replace(/\/\*[\s\S]*?\*\//g, '').slice(0, 2 * 1024 * 1024);
    if (text) { this.parseChunk(text, basePath, faces, '', 0); }
  }

  private static nextBrace(text: string, from: number): number {
    let quote = '';
    for (let index = from; index < text.length; index++) {
      const char = text[index];
      if (quote) {
        if (char === '\\') { index++; continue; }
        if (char === quote) { quote = ''; }
      } else if (char === '"' || char === "'") { quote = char; }
      else if (char === '{' || char === ';') { return index; }
    }
    return -1;
  }

  private static blockEnd(text: string, open: number): number {
    let depth = 0;
    let quote = '';
    for (let index = open; index < text.length; index++) {
      const char = text[index];
      if (quote) {
        if (char === '\\') { index++; continue; }
        if (char === quote) { quote = ''; }
      } else if (char === '"' || char === "'") { quote = char; }
      else if (char === '{') { depth++; }
      else if (char === '}') {
        depth--;
        if (depth === 0) { return index; }
      }
    }
    return text.length;
  }

  private parseChunk(text: string, basePath: string, faces: EpubFontFace[], media: string, depth: number): void {
    if (depth > 6 || this.rules.length >= 40000) { return; }
    let index = 0;
    while (index < text.length && this.rules.length < 40000) {
      while (index < text.length && /\s/.test(text[index])) { index++; }
      if (index >= text.length) { break; }
      if (text[index] === '@') {
        const boundary = EpubCss.nextBrace(text, index);
        if (boundary < 0) { break; }
        const prelude = text.slice(index, boundary).trim();
        if (text[boundary] === ';') { index = boundary + 1; continue; }
        const close = EpubCss.blockEnd(text, boundary);
        const inner = text.slice(boundary + 1, close);
        this.handleAtRule(prelude.toLowerCase(), prelude, inner, basePath, faces, media, depth);
        index = close + 1;
        continue;
      }
      const open = EpubCss.nextBrace(text, index);
      if (open < 0 || text[open] === ';') { break; }
      const close = EpubCss.blockEnd(text, open);
      const selectors = text.slice(index, open).trim();
      const declarations = EpubCss.parseDeclarations(text.slice(open + 1, close));
      if (declarations.size > 0 && selectors) { this.addRules(selectors, declarations, media); }
      index = close + 1;
    }
  }

  private handleAtRule(name: string, prelude: string, inner: string, basePath: string, faces: EpubFontFace[],
    media: string, depth: number): void {
    if (name.startsWith('@font-face')) {
      const face = EpubCss.parseFontFace(inner, basePath);
      if (face) { faces.push(face); }
    } else if (name.startsWith('@media')) {
      const condition = prelude.slice(6).trim();
      const combined = media ? `${media} and ${condition}` : condition;
      this.parseChunk(inner, basePath, faces, combined, depth + 1);
    } else if (name.startsWith('@supports') || name.startsWith('@layer')) {
      this.parseChunk(inner, basePath, faces, media, depth + 1);
    }
  }

  private addRules(selectors: string, declarations: Map<string, string>, media: string): void {
    for (const raw of EpubCss.splitTopLevel(selectors, ',')) {
      const selector = raw.trim();
      if (!selector || selector.length > 240) { continue; }
      const parsed = EpubCss.parseSelector(selector);
      if (!parsed || parsed.parts.length === 0) { continue; }
      this.rules.push(new EpubCssRule(parsed.parts, parsed.specificity, this.rules.length, media, declarations));
    }
  }

  private static splitTopLevel(text: string, separator: string): string[] {
    const result: string[] = [];
    let depth = 0;
    let quote = '';
    let start = 0;
    for (let index = 0; index < text.length; index++) {
      const char = text[index];
      if (quote) {
        if (char === '\\') { index++; continue; }
        if (char === quote) { quote = ''; }
      } else if (char === '"' || char === "'") { quote = char; }
      else if (char === '(' || char === '[') { depth++; }
      else if (char === ')' || char === ']') { depth = Math.max(0, depth - 1); }
      else if (char === separator && depth === 0) {
        result.push(text.slice(start, index));
        start = index + 1;
      }
    }
    result.push(text.slice(start));
    return result;
  }

  private static parseFontFace(body: string, basePath: string): EpubFontFace | undefined {
    const family = /font-family\s*:\s*([^;]+)/i.exec(body)?.[1]?.replace(/['"]/g, '').trim() ?? '';
    const source = /src\s*:\s*([^;]+)/i.exec(body)?.[1] ?? '';
    if (!family || !source) { return undefined; }
    const weightText = (/font-weight\s*:\s*([^;]+)/i.exec(body)?.[1] ?? '').trim().toLowerCase();
    const styleText = (/font-style\s*:\s*([^;]+)/i.exec(body)?.[1] ?? '').trim().toLowerCase();
    let weight: number | undefined = undefined;
    if (/^\d+(\.\d+)?$/.test(weightText)) {
      weight = Math.round(Math.max(100, Math.min(900, Number.parseFloat(weightText))));
    } else if (weightText.includes('bold')) { weight = 700; }
    else if (weightText === 'normal') { weight = 400; }
    const italic = styleText.includes('italic') || styleText.includes('oblique');
    const pattern: RegExp = /url\(\s*['"]?([^'")]+)['"]?\s*\)/gi;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(source)) !== null) {
      const url = match[1].trim();
      if (!url || /^data:/i.test(url)) { continue; }
      try {
        const path = EpubXml.path(basePath, url);
        if (!/\.(ttf|otf|ttc|woff2?)$/i.test(path)) { continue; }
        return { family, path, weight, italic };
      } catch (_error) { /* Try the next src entry. */ }
    }
    return undefined;
  }

  private static parseDeclarations(body: string): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const chunk of EpubCss.splitTopLevel(body, ';')) {
      const colon = chunk.indexOf(':');
      if (colon <= 0) { continue; }
      const property = chunk.slice(0, colon).trim().toLowerCase();
      const value = chunk.slice(colon + 1).replace(/!important/i, '').trim();
      if (property && value) { map.set(property, value); }
    }
    return map;
  }

  // ---------------------------------------------------------------- selector parsing

  private static parseSelector(text: string): EpubParsedSelector | undefined {
    const parts: EpubSelectorPart[] = [];
    let index = 0;
    let combinator = '';
    let seenSpace = false;
    let first = true;
    while (index < text.length) {
      const char = text[index];
      if (/\s/.test(char)) { seenSpace = true; index++; continue; }
      if (char === '>' || char === '+' || char === '~') {
        if (parts.length === 0) { return undefined; }
        combinator = char; seenSpace = false; index++; continue;
      }
      if (!first) {
        if (seenSpace && combinator === '') { combinator = ' '; }
        else if (!seenSpace && combinator === '') { return undefined; }
      } else if (combinator !== '') { return undefined; }
      const consumed = EpubCss.parseSimple(text, index);
      if (!consumed) { return undefined; }
      parts.push(new EpubSelectorPart(first ? '' : combinator, consumed.simple));
      index = consumed.next;
      first = false; combinator = ''; seenSpace = false;
    }
    if (parts.length === 0 || combinator !== '') { return undefined; }
    let specificity = 0;
    for (const part of parts) { specificity += EpubCss.specificityOf(part.simple); }
    return new EpubParsedSelector(parts, specificity);
  }

  private static parseSimple(text: string, from: number): EpubSimpleResult | undefined {
    const simple = new EpubSimpleSelector();
    let index = from;
    let any = false;
    if (index < text.length && (text[index] === '*' || /[a-zA-Z_]/.test(text[index]))) {
      if (text[index] === '*') { simple.tag = '*'; index++; any = true; }
      else {
        const start = index;
        while (index < text.length && /[\w-]/.test(text[index])) { index++; }
        simple.tag = text.slice(start, index).toLowerCase();
        any = true;
      }
    }
    while (index < text.length) {
      const char = text[index];
      if (char === '#') {
        index++;
        const start = index;
        while (index < text.length && /[\w-]/.test(text[index])) { index++; }
        if (index === start || simple.id) { return undefined; }
        simple.id = text.slice(start, index); any = true;
      } else if (char === '.') {
        index++;
        const start = index;
        while (index < text.length && /[\w-]/.test(text[index])) { index++; }
        if (index === start) { return undefined; }
        simple.classes.push(text.slice(start, index)); any = true;
      } else if (char === '[') {
        const close = text.indexOf(']', index + 1);
        if (close < 0) { return undefined; }
        const attr = EpubCss.parseAttrSelector(text.slice(index + 1, close));
        if (!attr) { return undefined; }
        simple.attrs.push(attr); index = close + 1; any = true;
      } else if (char === ':') {
        if (text[index + 1] === ':') { return undefined; }
        index++;
        const start = index;
        while (index < text.length && /[\w-]/.test(text[index])) { index++; }
        const name = text.slice(start, index).toLowerCase();
        if (!name) { return undefined; }
        let arg = '';
        if (text[index] === '(') {
          let depth = 0;
          const open = index;
          for (; index < text.length; index++) {
            if (text[index] === '(') { depth++; }
            else if (text[index] === ')') { depth--; if (depth === 0) { index++; break; } }
          }
          if (depth !== 0) { return undefined; }
          arg = text.slice(open + 1, index - 1).trim();
        }
        const pseudo = EpubCss.parsePseudo(name, arg);
        if (!pseudo) { return undefined; }
        simple.pseudos.push(pseudo); any = true;
      } else {
        break;
      }
    }
    if (!any) { return undefined; }
    return new EpubSimpleResult(simple, index);
  }

  private static parseAttrSelector(body: string): EpubAttrSelector | undefined {
    const match: RegExpExecArray | null = /^\s*([\w:-]+)\s*(?:([~|^$*]?=)\s*(?:"([^"]*)"|'([^']*)'|([^\s\]]+)))?\s*([iIsS])?\s*$/.exec(body);
    if (!match) { return undefined; }
    const name = match[1].toLowerCase();
    const op = match[2] ?? '';
    const value = match[3] ?? match[4] ?? match[5] ?? '';
    return new EpubAttrSelector(name, op, value, (match[6] ?? '').toLowerCase() === 'i');
  }

  private static parsePseudo(name: string, arg: string): EpubPseudo | undefined {
    const fixed: string[] = ['first-child', 'last-child', 'only-child', 'first-of-type', 'last-of-type',
      'only-of-type', 'empty', 'root', 'link', 'any-link'];
    if (fixed.indexOf(name) >= 0) { return new EpubPseudo(name, '', undefined); }
    if (name === 'nth-child' || name === 'nth-last-child' || name === 'nth-of-type' || name === 'nth-last-of-type') {
      if (!arg || !EpubCss.validNth(arg)) { return undefined; }
      return new EpubPseudo(name, arg.toLowerCase().replace(/\s+/g, ''), undefined);
    }
    if (name === 'not') {
      if (!arg) { return undefined; }
      const inner = EpubCss.parseSimple(arg, 0);
      if (!inner || inner.next !== arg.length) { return undefined; }
      return new EpubPseudo(name, '', inner.simple);
    }
    // Interactive/unsupported pseudo-classes (:hover, :focus, :lang, ...) never match in static text.
    return undefined;
  }

  private static validNth(value: string): boolean {
    return /^(?:odd|even|[+-]?\d+|[+-]?\d*n(?:\s*[+-]\s*\d+)?)$/i.test(value.trim());
  }

  private static specificityOf(simple: EpubSimpleSelector): number {
    let value = simple.id ? 100 : 0;
    value += (simple.classes.length + simple.attrs.length) * 10;
    for (const pseudo of simple.pseudos) {
      if (pseudo.inner) { value += EpubCss.specificityOf(pseudo.inner); }
      else { value += 10; }
    }
    if (simple.tag && simple.tag !== '*') { value += 1; }
    return value;
  }

  // ---------------------------------------------------------------- selector matching

  private static elements(parent: EpubXmlNode | undefined): EpubXmlNode[] {
    if (!parent) { return []; }
    return parent.children.filter((child: EpubXmlNode) => child.name !== '#text' && !child.name.startsWith('#'));
  }

  static matchPart(parts: EpubSelectorPart[], index: number, node: EpubXmlNode): boolean {
    if (!EpubCss.matchSimple(parts[index].simple, node)) { return false; }
    if (index === 0) { return true; }
    const combinator = parts[index].combinator;
    if (combinator === '>') {
      const parent = node.parent;
      return parent !== undefined && parent.name !== '#document' && EpubCss.matchPart(parts, index - 1, parent);
    }
    if (combinator === ' ') {
      let parent = node.parent;
      while (parent && parent.name !== '#document') {
        if (EpubCss.matchPart(parts, index - 1, parent)) { return true; }
        parent = parent.parent;
      }
      return false;
    }
    const siblings = EpubCss.elements(node.parent);
    const at = siblings.indexOf(node);
    if (at < 0) { return false; }
    if (combinator === '+') {
      return at > 0 && EpubCss.matchPart(parts, index - 1, siblings[at - 1]);
    }
    if (combinator === '~') {
      for (let cursor = at - 1; cursor >= 0; cursor--) {
        if (EpubCss.matchPart(parts, index - 1, siblings[cursor])) { return true; }
      }
    }
    return false;
  }

  private static matchSimple(simple: EpubSimpleSelector, node: EpubXmlNode): boolean {
    if (node.name === '#text' || node.name.startsWith('#')) { return false; }
    if (simple.tag && simple.tag !== '*' && node.name !== simple.tag) { return false; }
    if (simple.id && node.attr('id') !== simple.id) { return false; }
    if (simple.classes.length > 0) {
      const values = node.attr('class').split(/\s+/);
      for (const name of simple.classes) {
        if (values.indexOf(name) < 0) { return false; }
      }
    }
    for (const attr of simple.attrs) {
      if (!EpubCss.matchAttr(attr, node)) { return false; }
    }
    for (const pseudo of simple.pseudos) {
      if (!EpubCss.matchPseudo(pseudo, node)) { return false; }
    }
    return true;
  }

  private static matchAttr(attr: EpubAttrSelector, node: EpubXmlNode): boolean {
    if (!node.attributes.has(attr.name)) { return false; }
    if (!attr.op) { return true; }
    let actual = node.attr(attr.name);
    let wanted = attr.value;
    if (attr.insensitive) { actual = actual.toLowerCase(); wanted = wanted.toLowerCase(); }
    if (attr.op === '=') { return actual === wanted; }
    if (attr.op === '~=') { return wanted.length > 0 && actual.split(/\s+/).indexOf(wanted) >= 0; }
    if (attr.op === '|=') { return actual === wanted || actual.startsWith(`${wanted}-`); }
    if (attr.op === '^=') { return wanted.length > 0 && actual.startsWith(wanted); }
    if (attr.op === '$=') { return wanted.length > 0 && actual.endsWith(wanted); }
    if (attr.op === '*=') { return wanted.length > 0 && actual.includes(wanted); }
    return false;
  }

  private static matchPseudo(pseudo: EpubPseudo, node: EpubXmlNode): boolean {
    const name = pseudo.name;
    if (name === 'root') { return node.name === 'html' || node.parent?.name === '#document'; }
    if (name === 'empty') {
      for (const child of node.children) {
        if (child.name !== '#text' || child.value.trim().length > 0) { return false; }
      }
      return true;
    }
    if (name === 'link' || name === 'any-link') { return (node.name === 'a' || node.name === 'area') && node.attr('href').length > 0; }
    if (name === 'not') { return pseudo.inner !== undefined && !EpubCss.matchSimple(pseudo.inner, node); }
    const siblings = EpubCss.elements(node.parent);
    const at = siblings.indexOf(node);
    if (at < 0) { return false; }
    if (name === 'first-child') { return at === 0; }
    if (name === 'last-child') { return at === siblings.length - 1; }
    if (name === 'only-child') { return siblings.length === 1; }
    const same = siblings.filter((item: EpubXmlNode) => item.name === node.name);
    const typeAt = same.indexOf(node);
    if (typeAt < 0) { return false; }
    if (name === 'first-of-type') { return typeAt === 0; }
    if (name === 'last-of-type') { return typeAt === same.length - 1; }
    if (name === 'only-of-type') { return same.length === 1; }
    if (name === 'nth-child') { return EpubCss.matchNth(pseudo.arg, at + 1); }
    if (name === 'nth-last-child') { return EpubCss.matchNth(pseudo.arg, siblings.length - at); }
    if (name === 'nth-of-type') { return EpubCss.matchNth(pseudo.arg, typeAt + 1); }
    if (name === 'nth-last-of-type') { return EpubCss.matchNth(pseudo.arg, same.length - typeAt); }
    return false;
  }

  /** Matches CSS An+B expressions (`odd`, `even`, `2n+1`, `-n+3`, integer). */
  private static matchNth(expr: string, position: number): boolean {
    if (expr === 'odd') { return position % 2 === 1; }
    if (expr === 'even') { return position % 2 === 0; }
    if (/^[+-]?\d+$/.test(expr)) { return position === Number(expr); }
    const match: RegExpExecArray | null = /^([+-]?\d*)n(?:([+-]\d+))?$/.exec(expr);
    if (!match) { return false; }
    const rawA = match[1];
    const a = rawA === '' || rawA === '+' ? 1 : rawA === '-' ? -1 : Number(rawA);
    const b = match[2] ? Number(match[2]) : 0;
    if (a === 0) { return position === b; }
    const delta = position - b;
    return delta % a === 0 && delta / a >= 0;
  }

  // ---------------------------------------------------------------- media queries

  static mediaMatches(raw: string): boolean {
    for (const query of EpubCss.splitTopLevel(raw, ',')) {
      if (EpubCss.singleMediaMatches(query.trim().toLowerCase())) { return true; }
    }
    return false;
  }

  private static mediaLength(value: string): number {
    const match: RegExpExecArray | null = /^([0-9.]+)(px|em|rem|pt)?$/.exec(value.trim());
    if (!match) { return NaN; }
    const numeric = Number(match[1]);
    const unit = match[2] ?? 'px';
    if (unit === 'em' || unit === 'rem') { return numeric * 16; }
    if (unit === 'pt') { return numeric * 96 / 72; }
    return numeric;
  }

  private static singleMediaMatches(query: string): boolean {
    if (!query) { return true; }
    let negate = false;
    let body = query.replace(/\s+/g, ' ');
    if (body.startsWith('not ')) { negate = true; body = body.slice(4).trim(); }
    body = body.replace(/^only\s+/, '');
    const typeMatch: RegExpExecArray | null = /^([a-z-]+)/.exec(body);
    if (typeMatch && typeMatch[1] !== 'and') {
      const type = typeMatch[1];
      if (type === 'print' || type === 'speech') { return negate; }
      if (type !== 'all' && type !== 'screen') { return negate; }
    }
    const pattern: RegExp = /\(([^)]+)\)/g;
    let match: RegExpExecArray | null;
    let result = true;
    while ((match = pattern.exec(body)) !== null) {
      const feature = match[1];
      const colon = feature.indexOf(':');
      const name = (colon >= 0 ? feature.slice(0, colon) : feature).trim();
      const value = colon >= 0 ? feature.slice(colon + 1).trim() : '';
      let ok = true;
      if (name === 'min-width' || name === 'min-device-width') {
        const limit = EpubCss.mediaLength(value);
        if (Number.isFinite(limit)) { ok = EpubCss.viewportWidth >= limit; }
      } else if (name === 'max-width' || name === 'max-device-width') {
        const limit = EpubCss.mediaLength(value);
        if (Number.isFinite(limit)) { ok = EpubCss.viewportWidth <= limit; }
      } else if (name === 'min-height' || name === 'min-device-height') {
        const limit = EpubCss.mediaLength(value);
        if (Number.isFinite(limit)) { ok = EpubCss.viewportHeight >= limit; }
      } else if (name === 'max-height' || name === 'max-device-height') {
        const limit = EpubCss.mediaLength(value);
        if (Number.isFinite(limit)) { ok = EpubCss.viewportHeight <= limit; }
      } else if (name === 'orientation') {
        ok = value === 'landscape' ? EpubCss.viewportWidth > EpubCss.viewportHeight :
          value === 'portrait' ? EpubCss.viewportHeight >= EpubCss.viewportWidth : true;
      } else if (name === 'prefers-color-scheme') {
        ok = value === 'light' || value === 'dark' || value === 'no-preference';
      }
      result = result && ok;
    }
    return negate ? !result : result;
  }

  // ---------------------------------------------------------------- cascade and declarations

  /** Applies inherited, author and inline declarations in cascade order. */
  compute(node: EpubXmlNode, inherited: EpubCssStyle): EpubCssStyle {
    const style = inherited.clone();
    const matched: EpubCssRule[] = [];
    for (const rule of this.rules) {
      if (rule.matches(node)) { matched.push(rule); }
    }
    matched.sort((left: EpubCssRule, right: EpubCssRule): number =>
      left.specificity - right.specificity || left.order - right.order);
    for (const rule of matched) { EpubCss.applyDeclarations(style, rule.declarations); }
    const inline = node.attr('style');
    if (inline) { EpubCss.applyDeclarations(style, EpubCss.parseDeclarations(inline)); }
    return style;
  }

  static applyDeclarations(style: EpubCssStyle, declarations: Map<string, string>): void {
    declarations.forEach((value: string, property: string) => {
      EpubCss.apply(style, property, value);
    });
  }

  /** Applies one declaration; unsupported values leave the inherited style untouched. */
  static apply(style: EpubCssStyle, property: string, raw: string): void {
    const value = raw.trim().toLowerCase();
    if (!value) { return; }
    if (property === 'display') {
      if (value === 'none') { style.invisible = true; style.display = 'none'; }
      else {
        style.invisible = false;
        if (value === 'block' || value === 'inline' || value === 'inline-block' || value === 'table-cell' ||
          value === 'list-item' || value === 'table' || value === 'flex' || value === 'grid') { style.display = value; }
      }
    } else if (property === 'visibility') {
      if (value === 'hidden' || value === 'collapse') { style.invisible = true; }
      else if (value === 'visible') { style.invisible = false; }
    } else if (property === 'font-weight') {
      if (value === 'bold' || value === 'bolder' || /^[6-9]00$/.test(value)) { style.bold = true; }
      else if (value === 'normal' || value === 'lighter' || /^[1-5]00$/.test(value)) { style.bold = false; }
    } else if (property === 'font-style') {
      if (value === 'italic' || value === 'oblique') { style.italic = true; }
      else if (value === 'normal') { style.italic = false; }
    } else if (property === 'font-family') {
      style.fontFamily = EpubCss.parseFamily(value);
    } else if (property === 'text-decoration' || property === 'text-decoration-line') {
      if (value.includes('underline')) { style.underline = true; }
      else if (value === 'none') { style.underline = false; }
    } else if (property === 'vertical-align') {
      if (value === 'super') { style.sup = true; style.sub = false; }
      else if (value === 'sub') { style.sub = true; style.sup = false; }
      else if (value === 'baseline') { style.sup = false; style.sub = false; }
    } else if (property === 'font-size') {
      EpubCss.applyFontSize(style, value);
    } else if (property === 'text-align') {
      if (value === 'left' || value === 'start') { style.align = 'left'; }
      else if (value === 'center') { style.align = 'center'; }
      else if (value === 'right' || value === 'end') { style.align = 'right'; }
      else if (value === 'justify') { style.align = 'justify'; }
    } else if (property === 'text-indent') {
      EpubCss.applyIndent(style, value);
    } else if (property === 'text-transform') {
      if (value === 'uppercase' || value === 'lowercase' || value === 'capitalize' || value === 'none') {
        style.textTransform = value === 'none' ? '' : value;
      }
    } else if (property === 'letter-spacing') {
      if (value === 'normal') { style.letterSpacing = 0; }
      else {
        const length = EpubCss.lengthEm(value);
        if (Number.isFinite(length)) { style.letterSpacing = Math.max(-0.2, Math.min(1, length)); }
      }
    } else if (property === 'line-height') {
      if (value === 'normal') { style.lineHeight = 0; }
      else {
        let numeric = NaN;
        if (/^[0-9.]+$/.test(value)) { numeric = Number(value); }
        else if (/^[0-9.]+%$/.test(value)) { numeric = Number.parseFloat(value) / 100; }
        else if (/^[0-9.]+(em|rem)$/.test(value)) { numeric = Number.parseFloat(value); }
        else if (/^[0-9.]+(px|pt)$/.test(value)) { numeric = EpubCss.lengthEm(value) > 0 ? EpubCss.lengthEm(value) / 1 : NaN; }
        if (Number.isFinite(numeric) && numeric > 0) { style.lineHeight = Math.max(0.8, Math.min(3, numeric)); }
      }
    } else if (property === 'word-break') {
      if (value === 'break-all' || value === 'keep-all' || value === 'normal') { style.wordBreak = value === 'normal' ? '' : value; }
    } else if (property === 'overflow-wrap' || property === 'word-wrap') {
      if (value === 'break-word' || value === 'anywhere') { style.wordBreak = 'break-word'; }
      else if (value === 'normal') { style.wordBreak = ''; }
    } else if (property === 'list-style-type') {
      EpubCss.applyListStyle(style, value);
    } else if (property === 'list-style') {
      for (const token of value.split(/\s+/)) { EpubCss.applyListStyle(style, token); }
    } else if (property === 'white-space') {
      if (value === 'pre' || value === 'pre-wrap' || value === 'pre-line' || value === 'break-spaces') { style.pre = true; }
      else if (value === 'normal' || value === 'nowrap') { style.pre = false; }
    } else if (property === 'position') {
      if (value === 'static' || value === 'relative' || value === 'absolute' || value === 'fixed' || value === 'sticky') {
        style.position = value === 'static' ? '' : value;
      }
    } else if (property === 'float') {
      if (value === 'left' || value === 'right' || value === 'none') { style.float = value === 'none' ? '' : value; }
    } else if (property === 'clear') {
      if (value === 'left' || value === 'right' || value === 'both' || value === 'none') { style.clear = value === 'none' ? '' : value; }
    } else if (property === 'column-count' || property === 'columns') {
      const count = /^([0-9]+)/.exec(value) ? Number.parseInt(value, 10) : NaN;
      if (Number.isFinite(count) && count > 0) { style.columns = Math.min(4, count); }
    } else if (property === 'background' || property === 'background-color') {
      style.background = value === 'transparent' || value === 'none' ? '' : value;
    } else if (property === 'margin') {
      EpubCss.applyBox(style, value, 'margin');
    } else if (property.startsWith('margin-')) {
      EpubCss.applyBoxSide(style, property.slice(7), value, 'margin');
    } else if (property === 'padding') {
      EpubCss.applyBox(style, value, 'padding');
    } else if (property.startsWith('padding-')) {
      EpubCss.applyBoxSide(style, property.slice(8), value, 'padding');
    } else if (property === 'border' || property.startsWith('border-')) {
      EpubCss.applyBorder(style, property, value);
    }
  }

  private static parseFamily(value: string): string {
    const first = value.split(',')[0].trim().replace(/^['"]|['"]$/g, '').trim().toLowerCase();
    if (!first || EpubCss.genericFamilies.indexOf(first) >= 0) { return ''; }
    return first;
  }

  private static lengthEm(raw: string): number {
    const match: RegExpExecArray | null = /^([+-]?[0-9.]+)(em|rem|px|pt|pc|ch|%)?$/.exec(raw.trim());
    if (!match) { return NaN; }
    const numeric = Number(match[1]);
    if (!Number.isFinite(numeric)) { return NaN; }
    const unit = match[2] ?? 'px';
    if (unit === 'em' || unit === 'rem' || unit === 'ch') { return numeric; }
    if (unit === 'px') { return numeric / 16; }
    if (unit === 'pt') { return numeric / 12; }
    if (unit === 'pc') { return numeric; }
    if (unit === '%') { return numeric / 100; }
    return NaN;
  }

  private static applyBox(style: EpubCssStyle, value: string, kind: string): void {
    const tokens = value.split(/\s+/).filter((token: string) => token.length > 0);
    if (tokens.length === 0) { return; }
    const top = tokens[0];
    const right = tokens.length > 1 ? tokens[1] : top;
    const bottom = tokens.length > 2 ? tokens[2] : top;
    const left = tokens.length > 3 ? tokens[3] : right;
    EpubCss.applyBoxSide(style, 'top', top, kind);
    EpubCss.applyBoxSide(style, 'right', right, kind);
    EpubCss.applyBoxSide(style, 'bottom', bottom, kind);
    EpubCss.applyBoxSide(style, 'left', left, kind);
  }

  private static applyBoxSide(style: EpubCssStyle, side: string, raw: string, kind: string): void {
    const value = raw.trim().toLowerCase();
    let em = 0;
    if (value === 'auto' || value === '0' || value === 'none') { em = 0; }
    else { em = EpubCss.lengthEm(value); }
    if (!Number.isFinite(em)) { return; }
    em = Math.max(0, Math.min(8, em));
    if (kind === 'margin') {
      if (side === 'top') { style.marginTop = em; }
      else if (side === 'right') { style.marginRight = em; }
      else if (side === 'bottom') { style.marginBottom = em; }
      else if (side === 'left') { style.marginLeft = em; }
    } else {
      if (side === 'top') { style.paddingTop = em; }
      else if (side === 'right') { style.paddingRight = em; }
      else if (side === 'bottom') { style.paddingBottom = em; }
      else if (side === 'left') { style.paddingLeft = em; }
    }
  }

  private static borderWidth(token: string): number {
    if (token === 'thin') { return 1 / 16; }
    if (token === 'medium') { return 3 / 16; }
    if (token === 'thick') { return 5 / 16; }
    const em = EpubCss.lengthEm(token);
    return Number.isFinite(em) ? Math.max(0, Math.min(1, em)) : NaN;
  }

  private static applyBorder(style: EpubCssStyle, property: string, value: string): void {
    if (value === 'none' || value === '0' || value === '0px') {
      if (property === 'border-left') { style.borderLeft = 0; }
      else if (property === 'border-right') { style.borderRight = 0; }
      else if (property === 'border-top') { style.borderTop = 0; }
      else if (property === 'border-bottom') { style.borderBottom = 0; }
      else { style.borderLeft = 0; style.borderRight = 0; style.borderTop = 0; style.borderBottom = 0; }
      return;
    }
    const tokens = value.split(/\s+/);
    let width = NaN;
    for (const token of tokens) {
      const candidate = EpubCss.borderWidth(token);
      if (Number.isFinite(candidate)) { width = candidate; break; }
    }
    if (!Number.isFinite(width)) { return; }
    if (property === 'border-left') { style.borderLeft = width; }
    else if (property === 'border-right') { style.borderRight = width; }
    else if (property === 'border-top') { style.borderTop = width; }
    else if (property === 'border-bottom') { style.borderBottom = width; }
    else if (property === 'border' || property === 'border-width') {
      style.borderLeft = width; style.borderRight = width; style.borderTop = width; style.borderBottom = width;
    }
  }

  private static applyFontSize(style: EpubCssStyle, value: string): void {
    let factor = 0;
    if (value === 'xx-small' || value === 'x-small' || value === 'small' || value === 'smaller') { factor = 0.85; }
    else if (value === 'large' || value === 'x-large' || value === 'xx-large' || value === 'larger') { factor = 1.18; }
    else if (/^[0-9.]+(px|pt)$/.test(value)) {
      const px = value.endsWith('px') ? Number.parseFloat(value) : Number.parseFloat(value) * 96 / 72;
      if (Number.isFinite(px) && px > 0) { factor = px / 16; }
    } else {
      const match = /^([0-9.]+)(em|rem|%)$/.exec(value);
      if (match) {
        const numeric = Number(match[1]);
        if (Number.isFinite(numeric) && numeric > 0) { factor = match[2] === '%' ? numeric / 100 : numeric; }
      }
    }
    if (factor > 0) { style.scale = Math.max(0.7, Math.min(1.8, style.scale * factor)); }
  }

  private static applyIndent(style: EpubCssStyle, value: string): void {
    if (/^(0|0em|0rem|0px|0%|0pt|initial|none)$/.test(value)) { style.indent = 0; return; }
    if (/^(?:[0-9.]+)(em|rem|%|ch)$/.test(value)) { style.indent = 2; return; }
    if (/^[0-9.]+(px|pt)$/.test(value)) { style.indent = Number.parseFloat(value) <= 1 ? 0 : 2; }
  }

  private static applyListStyle(style: EpubCssStyle, value: string): void {
    if (value === 'none') { style.listStyle = 'none'; return; }
    if (EpubCss.listTokens.indexOf(value) >= 0) { style.listStyle = value; }
  }
}

class EpubParsedSelector {
  readonly parts: EpubSelectorPart[];
  readonly specificity: number;
  constructor(parts: EpubSelectorPart[], specificity: number) {
    this.parts = parts; this.specificity = specificity;
  }
}

class EpubSimpleResult {
  readonly simple: EpubSimpleSelector;
  readonly next: number;
  constructor(simple: EpubSimpleSelector, next: number) {
    this.simple = simple; this.next = next;
  }
}
