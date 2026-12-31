/**
 * 全局路由栈。页面内跳转一律通过 AppRouter.push，禁止硬编码 new NavPathStack。
 * 阅读器、设置等二级页接入时：在 Index 的 navDestination 里注册名字 → 组件。
 */
export class RouteName {
  static readonly gettingStarted: string = 'gettingStarted';
  static readonly legal: string = 'legal';
  static readonly legalDocument: string = 'legalDocument';
  static readonly data: string = 'data';
  static readonly privacyLock: string = 'privacyLock';
  static readonly appearance: string = 'appearance';
  static readonly personalization: string = 'personalization';
  static readonly readerThemes: string = 'readerThemes';
  static readonly themeEditor: string = 'themeEditor';
  static readonly fonts: string = 'fonts';
  static readonly reader: string = 'reader';
  static readonly pdfReader: string = 'pdfReader';
  static readonly notesCenter: string = 'notesCenter';
  static readonly bookDetail: string = 'bookDetail';
  static readonly stats: string = 'stats';
  static readonly replaceRules: string = 'replaceRules';
  static readonly libraryLayout: string = 'libraryLayout';
  static readonly preferences: string = 'preferences';
  static readonly cacheManagement: string = 'cacheManagement';
  static readonly aboutSupport: string = 'aboutSupport';
}

export class AppRouter {
  static readonly stack: NavPathStack = new NavPathStack();
  private static lastKey: string = '';
  private static lastPushAt: number = 0;

  /** Repeated taps on the same destination within 350 ms push one page, not a stack of duplicates. */
  static push(name: string, param?: Object): void {
    const key = `${name}:${param === undefined || param === null ? '' : String(param)}`;
    const now = Date.now();
    if (key === AppRouter.lastKey && now - AppRouter.lastPushAt < 350) { return; }
    AppRouter.lastKey = key;
    AppRouter.lastPushAt = now;
    AppRouter.stack.pushPathByName(name, param ?? null);
  }

  static pop(): void {
    AppRouter.lastKey = '';
    AppRouter.lastPushAt = 0;
    AppRouter.stack.pop();
  }
}
