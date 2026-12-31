import { common } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';

export interface AloudControls {
  play: () => void;
  pause: () => void;
  stop: () => void;
}

/**
 * System media-session bridge for read-aloud: shows playback state on the lock screen
 * and lets system controls pause/resume even when the reader UI is not in front.
 * Creation is best-effort so devices without AVSession keep working locally.
 */
export class ReaderAloudSession {
  private static instance: ReaderAloudSession = new ReaderAloudSession();
  static get shared(): ReaderAloudSession { return ReaderAloudSession.instance; }
  private session: avSession.AVSession | undefined = undefined;
  private context: common.Context | undefined = undefined;
  private ready: boolean = false;

  attach(context: common.Context): void { this.context = context; }

  async activate(title: string, controls: AloudControls): Promise<void> {
    if (!this.context) { return; }
    try {
      if (!this.session) {
        this.session = await avSession.createAVSession(this.context, 'DuskGlowReaderAloud', 'audio');
        await this.session.activate();
        this.session.on('play', () => controls.play());
        this.session.on('pause', () => controls.pause());
        this.session.on('stop', () => controls.stop());
      }
      this.ready = true;
      await this.session.setAVMetadata({
        assetId: 'duskglow-aloud', title: title, artist: 'DuskGlowReader',
        mediaImage: 'DuskGlowReader'
      });
    } catch (error) {
      console.warn('[DuskGlow] AVSession unavailable: ' + (error as Error).message);
      this.ready = false;
    }
  }

  async setPlaying(playing: boolean, title: string): Promise<void> {
    if (!this.ready || !this.session) { return; }
    try {
      await this.session.setAVMetadata({ assetId: 'duskglow-aloud', title: title, artist: 'DuskGlowReader' });
      await this.session.setAVPlaybackState({
        state: playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY :
          avSession.PlaybackState.PLAYBACK_STATE_PAUSE
      });
    } catch (error) {
      console.warn('[DuskGlow] AVSession playback state failed: ' + (error as Error).message);
    }
  }

  async release(): Promise<void> {
    if (!this.session) { return; }
    try {
      await this.session.setAVPlaybackState({ state: avSession.PlaybackState.PLAYBACK_STATE_STOP });
      await this.session.destroy();
    } catch (error) {
      console.warn('[DuskGlow] AVSession release failed: ' + (error as Error).message);
    } finally {
      this.session = undefined;
      this.ready = false;
    }
  }
}
