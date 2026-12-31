export interface AloudSentence {
  start: number;
  end: number;
}

/**
 * Sentence spans inside one paragraph. Offsets are relative to the paragraph text and
 * trimmed so speech and highlighting never include surrounding whitespace.
 */
export class AloudSentences {
  private static readonly maxLength: number = 160;

  private static isBoundary(ch: string): boolean {
    return ch === '。' || ch === '！' || ch === '？' || ch === '!' || ch === '?' || ch === '；' || ch === ';' ||
      ch === '…' || ch === '\n';
  }

  private static isCloser(ch: string): boolean {
    return ch === '”' || ch === '’' || ch === '」' || ch === '』' || ch === '）' || ch === ')' ||
      ch === '】' || ch === '》' || ch === '"' || ch === "'";
  }

  private static isSpace(ch: string): boolean {
    return ch === ' ' || ch === '\t' || ch === '\r' || ch === '\n';
  }

  static split(text: string): AloudSentence[] {
    const spans: AloudSentence[] = [];
    let start = 0;
    let index = 0;
    while (index < text.length) {
      const ch = text.charAt(index);
      const period = ch === '.' && (index + 1 >= text.length || AloudSentences.isSpace(text.charAt(index + 1)));
      if (!period && !AloudSentences.isBoundary(ch)) { index++; continue; }
      // Keep closing quotes, brackets and repeated marks with the sentence they end.
      let end = index + 1;
      while (end < text.length &&
        (AloudSentences.isBoundary(text.charAt(end)) || AloudSentences.isCloser(text.charAt(end)))) { end++; }
      AloudSentences.pushSpan(spans, text, start, end);
      start = end;
      index = end;
    }
    AloudSentences.pushSpan(spans, text, start, text.length);
    return spans;
  }

  private static pushSpan(spans: AloudSentence[], text: string, rawStart: number, rawEnd: number): void {
    let start = rawStart;
    let end = rawEnd;
    while (start < end && AloudSentences.isSpace(text.charAt(start))) { start++; }
    while (end > start && AloudSentences.isSpace(text.charAt(end - 1))) { end--; }
    if (start >= end) { return; }
    if (end - start > AloudSentences.maxLength) {
      AloudSentences.breakLong(spans, text, start, end);
      return;
    }
    spans.push({ start, end });
  }

  private static breakLong(spans: AloudSentence[], text: string, start: number, end: number): void {
    let cursor = start;
    while (end - cursor > AloudSentences.maxLength) {
      const limit = cursor + AloudSentences.maxLength;
      let cut = limit;
      for (let probe = limit; probe > cursor + 20; probe--) {
        const ch = text.charAt(probe);
        if (ch === '，' || ch === ',' || ch === '、' || ch === '：' || ch === ':' || ch === ' ') { cut = probe + 1; break; }
      }
      spans.push({ start: cursor, end: cut });
      cursor = cut;
      while (cursor < end && AloudSentences.isSpace(text.charAt(cursor))) { cursor++; }
    }
    if (cursor < end) { spans.push({ start: cursor, end }); }
  }

  /** First sentence whose end lies past `from`; undefined when the paragraph is finished. */
  static next(sentences: AloudSentence[], from: number): AloudSentence | undefined {
    for (const sentence of sentences) {
      if (sentence.end > from) { return sentence; }
    }
    return undefined;
  }
}
