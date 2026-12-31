import { EpubAssets } from '../../core/library/EpubAssets';

/** Reactive bridge that resolves an EPUB image path to a local file URI on demand. */
export class ReaderImageResolver {
  static observe(listener: () => void): () => void {
    return EpubAssets.observe(listener);
  }

  /** Drops the failure state for one illustration and resolves it again. */
  static retry(source: string): void {
    if (!source) { return; }
    void EpubAssets.resolve(source).catch((error: Error) => {
      console.warn('[DuskGlow] illustration retry failed: ' + error.message);
    });
  }

  static uri(source: string): string {
    if (!source) { return ''; }
    if (source.startsWith('file://')) { return source; }
    const cached = EpubAssets.cachedUri(source);
    if (cached) { return cached; }
    void EpubAssets.resolve(source).catch((error: Error) => {
      console.warn('[DuskGlow] illustration resolve failed: ' + error.message);
    });
    return '';
  }
}
