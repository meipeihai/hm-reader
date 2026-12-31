/** Offline glossaries: a small built-in reading vocabulary plus user-imported entries. */
export interface DictionaryEntry {
  term: string;
  reading: string;
  definition: string;
}

const BUILTIN: DictionaryEntry[] = [
  { term: '阒然', reading: 'qù rán', definition: '形容寂静无声的样子。' },
  { term: '踟蹰', reading: 'chí chú', definition: '心里迟疑，要走不走的样子。' },
  { term: '踌躇', reading: 'chóu chú', definition: '犹豫不决；也指从容自得的样子。' },
  { term: '氤氲', reading: 'yīn yūn', definition: '形容烟云、水气弥漫的样子。' },
  { term: '缱绻', reading: 'qiǎn quǎn', definition: '形容情意缠绵，难舍难分。' },
  { term: '荏苒', reading: 'rěn rǎn', definition: '（时间）渐渐过去。' },
  { term: '缄默', reading: 'jiān mò', definition: '闭口不言。' },
  { term: '旖旎', reading: 'yǐ nǐ', definition: '形容姿态柔和美好，也形容风光秀丽。' },
  { term: '缥缈', reading: 'piāo miǎo', definition: '形容隐隐约约、若有若无。' },
  { term: '婆娑', reading: 'pó suō', definition: '形容枝叶纷披、盘旋舞蹈的样子。' },
  { term: '迤逦', reading: 'yǐ lǐ', definition: '曲折连绵地延伸。' },
  { term: '岑寂', reading: 'cén jì', definition: '寂静；寂寞冷清。' },
  { term: '静谧', reading: 'jìng mì', definition: '安静；宁静。' },
  { term: '怅然', reading: 'chàng rán', definition: '因不如意而感到不痛快。' },
  { term: '惘然', reading: 'wǎng rán', definition: '失意的样子；心里好像失掉了什么东西。' },
  { term: '莞尔', reading: 'wǎn ěr', definition: '形容微笑的样子（多指微笑）。' },
  { term: '睥睨', reading: 'pì nì', definition: '斜着眼睛看，表示傲视或厌恶。' },
  { term: '倏忽', reading: 'shū hū', definition: '很快地；忽然。' },
  { term: '须臾', reading: 'xū yú', definition: '极短的时间；片刻。' },
  { term: '澹泊', reading: 'dàn bó', definition: '恬静寡欲，不追求名利。' },
  { term: '喟叹', reading: 'kuì tàn', definition: '因感慨而叹气。' },
  { term: '昭然', reading: 'zhāo rán', definition: '很明显的样子。' },
  { term: '俨然', reading: 'yǎn rán', definition: '形容庄重严肃；也可表示很像。' },
  { term: '翩跹', reading: 'piān xiān', definition: '形容轻快地跳舞或飞舞。' },
  { term: '寂寥', reading: 'jì liáo', definition: '寂静空旷；冷落萧条。' },
  { term: '苍茫', reading: 'cāng máng', definition: '空阔辽远，没有边际。' },
  { term: '阑珊', reading: 'lán shān', definition: '将尽；衰落。' },
  { term: '蹉跎', reading: 'cuō tuó', definition: '光阴白白地过去。' },
  { term: '踯躅', reading: 'zhí zhú', definition: '徘徊不前。' },
  { term: '龃龉', reading: 'jǔ yǔ', definition: '上下齿不相对；比喻意见不合。' },
  { term: '逡巡', reading: 'qūn xún', definition: '有所顾虑而徘徊不前。' },
  { term: '袅袅', reading: 'niǎo niǎo', definition: '形容烟气缭绕上升，或声音绵长不绝。' }
];

export class OfflineDictionary {
  private static userEntries: DictionaryEntry[] = [];

  static builtin(): DictionaryEntry[] {
    return BUILTIN;
  }

  static setUserEntries(entries: DictionaryEntry[]): void {
    OfflineDictionary.userEntries = entries.slice(0, 50000);
  }

  static userCount(): number {
    return OfflineDictionary.userEntries.length;
  }

  /** Parses a line-based glossary: `词条<TAB|空格|：>释义`, optional pinyin in parentheses. */
  static parseImport(text: string): DictionaryEntry[] {
    const entries: DictionaryEntry[] = [];
    const lines = text.split(/\r?\n/);
    for (const line of lines) {
      const trimmed = line.trim();
      if (!trimmed || trimmed.startsWith('#')) { continue; }
      const match = /^([^\s:：\t]{1,12})\s*(?:[（(]([^）)]{1,20})[）)])?\s*[\t:： ]\s*(.+)$/.exec(trimmed);
      if (!match) { continue; }
      const definition = match[3].trim().slice(0, 300);
      if (!definition) { continue; }
      entries.push({ term: match[1], reading: (match[2] ?? '').trim(), definition: definition });
      if (entries.length >= 20000) { break; }
    }
    return entries;
  }

  private static all(): DictionaryEntry[] {
    return OfflineDictionary.userEntries.concat(BUILTIN);
  }

  private static clean(query: string): string {
    return query.replace(/^[\s"'“”‘’《》「」『』（）()【】\[\]，。、；：!?！？.,;:]+/, '')
      .replace(/[\s"'“”‘’《》「」『』（）()【】\[\]，。、；：!?！？.,;:]+$/, '').trim();
  }

  /** Looks a selected word up offline: exact match first, then containing entries. */
  static lookup(query: string): DictionaryEntry[] {
    const term = OfflineDictionary.clean(query);
    if (!term || term.length > 24) { return []; }
    const entries = OfflineDictionary.all();
    const exact: DictionaryEntry[] = [];
    const partial: DictionaryEntry[] = [];
    for (const entry of entries) {
      if (entry.term === term) { exact.push(entry); continue; }
      if (term.length >= 2 && (entry.term.includes(term) || term.includes(entry.term))) { partial.push(entry); }
      if (exact.length + partial.length > 120) { break; }
    }
    return exact.concat(partial).slice(0, 8);
  }
}
