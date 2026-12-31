import { ReaderCurl } from './ReaderCurl';

/**
 * Drives a tap-driven page curl frame by frame. animateTo only interpolates rendered properties,
 * while a Canvas repaints when its @Param values change, so the curl needs real per-frame updates.
 */
export class ReaderCurlRunner {
  private timer: number = -1;
  private token: number = 0;

  stop(): void {
    this.token++;
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  /** Animates progress and delta from their current values to the target, then calls onDone once. */
  run(startProgress: number, endProgress: number, startDelta: number, endDelta: number,
    duration: number, update: (progress: number, delta: number) => void, onDone: () => void): void {
    this.stop();
    const token: number = this.token;
    const total: number = Math.max(1, duration);
    const startedAt: number = Date.now();
    const step = (): void => {
      if (token !== this.token) { return; }
      const ratio: number = Math.min(1, (Date.now() - startedAt) / total);
      const eased: number = ReaderCurl.ease(ratio);
      update(startProgress + (endProgress - startProgress) * eased,
        startDelta + (endDelta - startDelta) * eased);
      if (ratio >= 1) {
        this.stop();
        onDone();
      }
    };
    this.timer = setInterval(step, 16);
    step();
  }
}
