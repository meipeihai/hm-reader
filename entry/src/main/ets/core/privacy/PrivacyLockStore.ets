import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const PIN_ITERATIONS: number = 120000;
const PIN_SALT_BYTES: number = 16;

/**
 * Offline PIN lock for the private shelf. Only a salted PBKDF2-HMAC-SHA256 digest is persisted,
 * never the PIN itself. Legacy single-round SHA-256 digests are upgraded on the next successful
 * unlock. Failed attempts back off (1 s / 5 s / 30 s / 5 min) and the window blocks screenshots
 * while the lock is enabled.
 */
@ObservedV2
export class PrivacyLockStore {
  static readonly shared: PrivacyLockStore = new PrivacyLockStore();
  private static readonly KEY_HASH: string = 'privacy_pin_hash';
  @Trace enabled: boolean = false;
  @Trace locked: boolean = false;
  @Trace error: string = '';
  @Trace cooldownSeconds: number = 0;
  private prefs: preferences.Preferences | undefined = undefined;
  private context: common.Context | undefined = undefined;
  private digest: string = '';
  private failedAttempts: number = 0;
  private blockedUntil: number = 0;

  async initialize(context: common.Context): Promise<void> {
    this.context = context;
    try {
      this.prefs = await preferences.getPreferences(context, { name: 'privacy_lock_v1' });
      this.digest = String(await this.prefs.get(PrivacyLockStore.KEY_HASH, ''));
      this.enabled = this.digest.length > 0;
      this.locked = this.enabled;
      this.error = '';
      this.cooldownSeconds = 0;
      this.failedAttempts = 0;
      this.blockedUntil = 0;
      void this.syncWindowPrivacy();
    } catch (error) {
      hilog.error(0x0000, 'DuskGlowPrivacy', 'Lock store unavailable: %{public}s', (error as Error).message);
      this.error = '隐私锁暂时不可用';
    }
  }

  private hex(bytes: Uint8Array): string {
    return Array.from(bytes).map((b: number) => b.toString(16).padStart(2, '0')).join('');
  }

  private unhex(text: string): Uint8Array {
    const bytes = new Uint8Array(Math.floor(text.length / 2));
    for (let index = 0; index < bytes.length; index++) {
      bytes[index] = parseInt(text.slice(index * 2, index * 2 + 2), 16);
    }
    return bytes;
  }

  /** Legacy single-round digest, kept only to verify and upgrade older installs. */
  private async legacyHash(pin: string): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: new util.TextEncoder().encodeInto(`dusk:${pin}`) });
    return this.hex((await md.digest()).data);
  }

  /** Returns "v2:<iterations>:<saltHex>:<hashHex>". */
  private async hashV2(pin: string, salt?: Uint8Array): Promise<string> {
    const actualSalt = salt ?? (await cryptoFramework.createRandom().generateRandom(PIN_SALT_BYTES)).data;
    const kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
    const spec: cryptoFramework.PBKDF2Spec = {
      algName: 'PBKDF2',
      password: new util.TextEncoder().encodeInto(pin),
      salt: actualSalt,
      iterations: PIN_ITERATIONS,
      keySize: 32
    };
    const secret = await kdf.generateSecret(spec);
    return `v2:${PIN_ITERATIONS}:${this.hex(actualSalt)}:${this.hex(secret.data)}`;
  }

  private static safeEqual(first: string, second: string): boolean {
    if (first.length !== second.length) { return false; }
    let diff = 0;
    for (let index = 0; index < first.length; index++) {
      diff |= first.charCodeAt(index) ^ second.charCodeAt(index);
    }
    return diff === 0;
  }

  private async verify(pin: string): Promise<boolean> {
    if (!this.digest) { return false; }
    if (this.digest.startsWith('v2:')) {
      const parts = this.digest.split(':');
      if (parts.length !== 4) { return false; }
      const iterations = Number(parts[1]);
      const salt = this.unhex(parts[2]);
      if (!Number.isFinite(iterations) || iterations < 10000 || salt.length === 0) { return false; }
      const kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
      const spec: cryptoFramework.PBKDF2Spec = {
        algName: 'PBKDF2',
        password: new util.TextEncoder().encodeInto(pin),
        salt: salt,
        iterations: iterations,
        keySize: 32
      };
      const secret = await kdf.generateSecret(spec);
      return PrivacyLockStore.safeEqual(this.hex(secret.data), parts[3]);
    }
    const legacy = await this.legacyHash(pin);
    if (PrivacyLockStore.safeEqual(legacy, this.digest)) {
      // Upgrade the stored digest; a failed write must not lose the unlocked session.
      try {
        if (this.prefs) {
          const upgraded = await this.hashV2(pin);
          await this.prefs.put(PrivacyLockStore.KEY_HASH, upgraded);
          await this.prefs.flush();
          this.digest = upgraded;
        }
      } catch (_) { /* legacy digest keeps working until the next attempt */ }
      return true;
    }
    return false;
  }

  private static valid(pin: string): boolean { return /^\d{4,8}$/.test(pin); }

  private backoffMs(attempts: number): number {
    if (attempts >= 8) { return 5 * 60 * 1000; }
    if (attempts >= 5) { return 30000; }
    if (attempts >= 3) { return 5000; }
    if (attempts >= 2) { return 1000; }
    return 0;
  }

  async enable(pin: string): Promise<void> {
    if (!this.prefs) { throw new Error('隐私锁正在加载，请稍后重试'); }
    if (!PrivacyLockStore.valid(pin)) { throw new Error('请输入 4–8 位数字密码'); }
    const value = await this.hashV2(pin);
    await this.prefs.put(PrivacyLockStore.KEY_HASH, value);
    await this.prefs.flush();
    this.digest = value; this.enabled = true; this.locked = false; this.error = '';
    this.failedAttempts = 0; this.blockedUntil = 0; this.cooldownSeconds = 0;
    void this.syncWindowPrivacy();
  }

  async disable(pin: string): Promise<void> {
    if (!await this.unlock(pin)) { throw new Error(this.error || '密码不正确'); }
    if (!this.prefs) { return; }
    await this.prefs.delete(PrivacyLockStore.KEY_HASH);
    await this.prefs.flush();
    this.digest = ''; this.enabled = false; this.locked = false; this.error = '';
    void this.syncWindowPrivacy();
  }

  async unlock(pin: string): Promise<boolean> {
    const now = Date.now();
    if (this.blockedUntil > now) {
      this.cooldownSeconds = Math.ceil((this.blockedUntil - now) / 1000);
      this.error = `尝试过于频繁，请 ${this.cooldownSeconds} 秒后再试`;
      return false;
    }
    if (!this.digest) {
      this.error = '隐私锁尚未开启';
      return false;
    }
    let ok = false;
    try { ok = await this.verify(pin); }
    catch (_) { this.error = '密码校验失败，请重试'; return false; }
    if (ok) {
      this.locked = false; this.error = ''; this.failedAttempts = 0;
      this.blockedUntil = 0; this.cooldownSeconds = 0;
      return true;
    }
    this.failedAttempts++;
    const delay = this.backoffMs(this.failedAttempts);
    if (delay > 0) {
      this.blockedUntil = Date.now() + delay;
      this.cooldownSeconds = Math.ceil(delay / 1000);
      this.error = `密码不正确，请 ${this.cooldownSeconds} 秒后再试`;
    } else {
      this.error = '密码不正确，请重试';
    }
    return false;
  }

  /** Called by the host when the app leaves the foreground; also available from the settings page. */
  lock(): void {
    if (this.enabled) {
      this.locked = true;
      this.error = '';
      this.cooldownSeconds = 0;
    }
  }

  /** Hides app content in the recents thumbnail and blocks screenshots while the lock is enabled. */
  async syncWindowPrivacy(): Promise<void> {
    if (!this.context) { return; }
    try {
      const main = await window.getLastWindow(this.context);
      await main.setWindowPrivacyMode(this.enabled);
    } catch (_) { /* Older systems or test contexts simply keep screenshots available. */ }
  }
}
