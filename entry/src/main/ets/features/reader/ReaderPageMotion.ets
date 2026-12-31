import { ReaderMode } from '../../core/library/ReaderMode';
import { ReaderMotion } from '../../core/theme/Tokens';

export class ReaderPageMotion {
  static drag(delta: number, width: number, hasNeighbour: boolean): number {
    if (hasNeighbour) { return Math.max(-width, Math.min(width, delta)); }
    const limit = width * ReaderMotion.rubberFraction;
    return Math.sign(delta) * limit * (1 - Math.exp(-Math.abs(delta) / (limit * ReaderMotion.rubberResistance)));
  }

  static commits(delta: number, velocity: number, width: number, hasNeighbour: boolean): boolean {
    if (!hasNeighbour || width <= 0 || delta === 0) { return false; }
    const direction = Math.sign(delta);
    const speed = velocity * direction;
    return speed >= ReaderMotion.flingVelocity ||
      (speed > -ReaderMotion.flingVelocity && Math.abs(delta) >= width * ReaderMotion.commitFraction);
  }

  /**
   * The sheet under the finger always follows the drag in every mode. Cover/simulation
   * keep the revealed neighbour stationary instead, which works symmetrically in both
   * directions (dragging back used to hide the incoming page behind the current one).
   */
  static current(_mode: ReaderMode, delta: number, _hasPrevious: boolean): number {
    return delta;
  }

  static previous(mode: ReaderMode, delta: number, width: number): number {
    return mode === ReaderMode.Cover ? 0 : -width + delta;
  }

  static next(mode: ReaderMode, delta: number, width: number): number {
    return mode === ReaderMode.Cover ? 0 : width + delta;
  }
}
