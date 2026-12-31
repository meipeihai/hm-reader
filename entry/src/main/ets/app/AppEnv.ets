@ObservedV2
class WindowInsets {
  @Trace top: number = 0;
  @Trace bottom: number = 0;
}

/** Window insets stay observable when rotating or entering split screen. */
export class AppEnv {
  private static insets: WindowInsets = new WindowInsets();
  private static listeners: Set<() => void> = new Set();
  /** 状态栏高度（vp），页面顶部避让用 */
  static get topAvoidVp(): number { return AppEnv.insets.top; }
  static set topAvoidVp(value: number) {
    if (AppEnv.insets.top === value) { return; }
    AppEnv.insets.top = value;
    AppEnv.notify();
  }
  /** 底部导航指示条高度（vp），悬浮控件底部避让用 */
  static get bottomAvoidVp(): number { return AppEnv.insets.bottom; }
  static set bottomAvoidVp(value: number) {
    if (AppEnv.insets.bottom === value) { return; }
    AppEnv.insets.bottom = value;
    AppEnv.notify();
  }
  /** 存在系统底部导航条时，确保避让高度满足鸿蒙 UX 规范的 28vp 下限 */
  static get safeBottomVp(): number {
    return AppEnv.insets.bottom > 0 ? Math.max(AppEnv.insets.bottom, 28) : 0;
  }
  /** Lets the pager re-flow when the gesture bar, split screen or rotation changes insets. */
  static observeInsets(listener: () => void): () => void {
    AppEnv.listeners.add(listener);
    return () => { AppEnv.listeners.delete(listener); };
  }
  private static notify(): void {
    AppEnv.listeners.forEach((listener: () => void) => listener());
  }

  private static importQueue: string[] = [];

  /** Files shared into the app wait here until the shelf is ready to import them. */
  static pushImport(uri: string): void {
    if (uri && !AppEnv.importQueue.includes(uri)) { AppEnv.importQueue.push(uri); }
  }

  static takeImports(): string[] {
    const queued = AppEnv.importQueue;
    AppEnv.importQueue = [];
    return queued;
  }
}
