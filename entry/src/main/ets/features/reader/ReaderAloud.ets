import { textToSpeech } from '@kit.CoreSpeechKit';
import { TextDocument } from '../../core/library/TextDocument';
import { AloudText } from '../../core/library/AloudText';
import { AloudSentence, AloudSentences } from '../../core/library/AloudSentences';
import { ReaderAloudSession } from './ReaderAloudSession';

/** Offline system voices exposed by CoreSpeechKit on this platform. */
export enum AloudVoice {
  female = 13,
  male = 21
}

export class AloudOptions {
  readonly voice: AloudVoice;
  /** Speaking rate multiplier understood by the engine's extraParams. */
  readonly speed: number;
  constructor(voice: AloudVoice = AloudVoice.female, speed: number = 1) {
    this.voice = voice;
    this.speed = speed;
  }
  withSpeed(speed: number): AloudOptions {
    return new AloudOptions(this.voice, Math.min(3, Math.max(0.5, speed)));
  }
  withVoice(voice: AloudVoice): AloudOptions {
    return new AloudOptions(voice, this.speed);
  }
}

/**
 * Foreground system TTS.
 *
 * Design points that matter for correctness:
 * - One engine instance, created lazily and reused; CoreSpeechKit allows few instances.
 * - Every utterance carries a revision-scoped request id, so callbacks from a stopped or
 *   replaced request can never advance the reader (stale-completion guard).
 * - Text is normalized for speech first: decorative marks are silent, ellipses become
 *   pauses. Otherwise the engine reads out typography instead of prose.
 * - Progress is reported per paragraph so the page follows along, and the callback is the
 *   only place that advances, which keeps pause/seek from racing the engine.
 */
@ObservedV2
export class ReaderAloud {
  @Trace visible: boolean = false;
  @Trace playing: boolean = false;
  @Trace starting: boolean = false;
  @Trace error: string = '';
  @Trace options: AloudOptions = new AloudOptions();
  /** Chapter-relative paragraph index currently being spoken. */
  @Trace paragraphIndex: number = 0;
  /** Absolute document offsets of the sentence being spoken; equal when idle. */
  @Trace sentenceStart: number = 0;
  @Trace sentenceEnd: number = 0;
  /** Sleep timer in minutes (0 = off) and whole seconds left before speech stops. */
  @Trace sleepMinutes: number = 0;
  @Trace sleepRemaining: number = 0;

  private engine: textToSpeech.TextToSpeechEngine | undefined = undefined;
  private engineVoice: AloudVoice = AloudVoice.female;
  private revision: number = 0;
  private requestId: string = '';
  private document: TextDocument | undefined = undefined;
  private index: number = 0;
  private startOffset: number = 0;
  private resumeOffset: number = 0;
  private sleepTimer: number = -1;
  private onSeek: (offset: number) => void = () => {};

  get supported(): boolean { return true; }
  /** Offset of the sentence currently being spoken (or the last one before pausing). */
  get resumeAt(): number { return this.resumeOffset; }

  async play(document: TextDocument, offset: number, onSeek: (offset: number) => void): Promise<void> {
    this.pause();
    this.visible = true; this.starting = true; this.error = '';
    const revision = ++this.revision;
    this.document = document;
    this.index = Math.max(0, document.paragraphAt(offset));
    this.startOffset = Math.max(0, offset);
    this.resumeOffset = this.startOffset;
    this.paragraphIndex = this.index;
    this.sentenceStart = this.startOffset;
    this.sentenceEnd = this.startOffset;
    this.onSeek = onSeek;
    try {
      await this.ensureEngine(revision);
      if (revision !== this.revision) { return; }
      this.playing = true;
      this.speak();
      void this.syncSession(true);
    } catch (_) {
      if (revision === this.revision) {
        this.playing = false;
        this.error = '朗读暂不可用，请检查系统语音设置后重试';
      }
    } finally {
      if (revision === this.revision) { this.starting = false; }
    }
  }

  /** Creates the engine once, then reuses it. Voice changes rebuild the engine. */
  private async ensureEngine(revision: number): Promise<void> {
    if (this.engine && this.engineVoice === this.options.voice) { return; }
    this.shutdownEngine();
    const engine = await textToSpeech.createEngine({
      language: 'zh-CN',
      person: this.options.voice,
      online: 0
    });
    if (revision !== this.revision) { engine.shutdown(); return; }
    this.engine = engine;
    this.engineVoice = this.options.voice;
    const listener: textToSpeech.SpeakListener = {
      onStart: (_id: string, _response: textToSpeech.StartResponse): void => {},
      onComplete: (id: string, response: textToSpeech.CompleteResponse): void => {
        // type 1 = utterance finished; anything else is a partial/segment boundary.
        if (id !== this.requestId || response.type !== 1 || !this.playing) { return; }
        // startOffset now points past the finished sentence, so speak() moves to the next one.
        this.speak();
      },
      onStop: (_id: string, _response: textToSpeech.StopResponse): void => {},
      onError: (id: string, _code: number, _message: string): void => {
        if (id !== this.requestId) { return; }
        this.playing = false;
        this.error = '朗读暂不可用，请检查系统语音设置后重试';
      }
    };
    engine.setListener(listener);
  }

  private shutdownEngine(): void {
    try { this.engine?.shutdown(); } catch (_) { /* Shutdown stays idempotent. */ }
    this.engine = undefined;
  }

  /** Moves to the next speakable paragraph; stops cleanly at the end of the document. */
  private advance(): void {
    const document = this.document;
    if (!document) { this.playing = false; return; }
    this.index++;
    this.startOffset = 0;
    // Skip images and paragraphs that are only punctuation.
    while (this.index < document.paragraphs.length) {
      const paragraph = document.paragraphs[this.index];
      if (!paragraph.image && !AloudText.from(paragraph.text).empty) { break; }
      this.index++;
    }
    if (this.index >= document.paragraphs.length) {
      this.playing = false;
      this.paragraphIndex = Math.max(0, document.paragraphs.length - 1);
      this.sentenceStart = 0;
      this.sentenceEnd = 0;
      return;
    }
    this.paragraphIndex = this.index;
    this.speak();
  }

  /**
   * Speaks one sentence at a time from `startOffset`. Each sentence carries its own request id
   * and offset range, which gives sentence-level highlighting and keeps stale completions out.
   */
  private speak(): void {
    const document = this.document;
    const engine = this.engine;
    if (!document || !engine || !this.playing) { return; }
    const paragraph = document.paragraphs[this.index];
    if (!paragraph) { this.playing = false; return; }
    const within = Math.max(0, Math.min(paragraph.text.length, this.startOffset - paragraph.offset));
    const first = AloudSentences.split(paragraph.text);
    const sentence: AloudSentence | undefined = AloudSentences.next(first, within);
    if (!sentence) { this.advance(); return; }
    const from = Math.max(within, sentence.start);
    const piece = AloudText.from(paragraph.text.slice(from, sentence.end));
    if (piece.empty) { this.startOffset = paragraph.offset + sentence.end; this.speak(); return; }
    const baseOffset = paragraph.offset + from + piece.leadingOffset;
    this.sentenceStart = baseOffset;
    this.sentenceEnd = paragraph.offset + sentence.end;
    this.resumeOffset = baseOffset;
    this.startOffset = paragraph.offset + sentence.end;
    this.requestId = `dusk-${this.revision}P${this.index}S${sentence.end}`;
    this.onSeek(baseOffset);
    try {
      const params: textToSpeech.SpeakParams = { requestId: this.requestId };
      if (this.options.speed !== 1) {
        // CoreSpeechKit takes rate/volume/pitch through extraParams; undocumented keys are
        // ignored by the engine rather than rejected, so this stays safe on older builds.
        params.extraParams = { 'speed': this.options.speed };
      }
      engine.speak(piece.text, params);
    } catch (_) {
      this.playing = false;
      this.error = '无法开始朗读，请重试';
    }
  }

  /** Applies a new rate; takes effect on the next paragraph to avoid mid-sentence jumps. */
  setSpeed(speed: number): void {
    this.options = this.options.withSpeed(speed);
  }

  /** Switching voice rebuilds the engine, so stop first and let the caller resume. */
  async setVoice(voice: AloudVoice): Promise<void> {
    if (this.options.voice === voice) { return; }
    const wasPlaying = this.playing;
    const document = this.document;
    const seek = this.onSeek;
    const resumeOffset = this.resumeOffset;
    this.pause();
    this.options = this.options.withVoice(voice);
    this.shutdownEngine();
    if (wasPlaying && document) { await this.play(document, resumeOffset, seek); }
  }

  /** Sleep timer: stops playback after the chosen number of minutes; 0 turns it off. */
  setSleepTimer(minutes: number): void {
    this.clearSleepTimer();
    const bounded = Number.isFinite(minutes) ? Math.max(0, Math.min(180, Math.round(minutes))) : 0;
    this.sleepMinutes = bounded;
    this.sleepRemaining = bounded * 60;
    if (bounded === 0) { return; }
    const deadline = Date.now() + bounded * 60000;
    this.sleepTimer = setInterval(() => {
      const left = Math.ceil((deadline - Date.now()) / 1000);
      if (left <= 0) {
        this.stop();
        return;
      }
      this.sleepRemaining = left;
    }, 1000);
  }

  private clearSleepTimer(): void {
    if (this.sleepTimer !== -1) { clearInterval(this.sleepTimer); this.sleepTimer = -1; }
  }

  private async syncSession(playing: boolean): Promise<void> {
    const title = this.document?.chapters[0]?.title ?? 'DuskGlowReader';
    if (playing) {
      await ReaderAloudSession.shared.activate(title, {
        play: () => { if (this.document) { void this.play(this.document, this.resumeOffset, this.onSeek); } },
        pause: () => { this.pause(); void ReaderAloudSession.shared.setPlaying(false, title); },
        stop: () => { this.stop(); void ReaderAloudSession.shared.setPlaying(false, title); }
      });
    }
    await ReaderAloudSession.shared.setPlaying(playing, title);
  }

  pause(): void {
    this.revision++;
    this.requestId = '';
    this.playing = false;
    this.starting = false;
    try { this.engine?.stop(); } catch (_) { /* The engine may already be stopped. */ }
    void this.syncSession(false);
  }

  /** Stops and hides the panel; the engine is kept for the next session. */
  stop(): void {
    this.pause();
    this.clearSleepTimer();
    this.sleepMinutes = 0;
    this.sleepRemaining = 0;
    this.sentenceStart = 0;
    this.sentenceEnd = 0;
    this.visible = false;
    this.error = '';
  }

  dispose(): void {
    this.stop();
    void ReaderAloudSession.shared.release();
    this.shutdownEngine();
    this.document = undefined;
    this.onSeek = () => {};
  }
}
