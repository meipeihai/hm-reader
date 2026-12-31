import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { BackupCipher } from './BackupCipher';
import { LibraryBackup } from './LibraryBackup';
import { LocalFiles } from '../files/LocalFiles';

export interface AutoBackupRecord {
  at: number;
  name: string;
  bytes: number;
}

const PREFS_NAME: string = 'reader_auto_backup_v1';
const MAX_HISTORY: number = 5;

/** Scheduled local encrypted snapshots kept inside app-private filesDir. */
@ObservedV2
export class AutoBackup {
  private static instance: AutoBackup = new AutoBackup();
  static get shared(): AutoBackup { return AutoBackup.instance; }

  @Trace enabled: boolean = false;
  @Trace intervalDays: number = 7;
  @Trace passphrase: string = '';
  @Trace lastAt: number = 0;
  @Trace history: AutoBackupRecord[] = [];
  @Trace status: string = '未开启';
  private context: common.Context | undefined = undefined;
  private prefs: preferences.Preferences | undefined = undefined;
  private running: boolean = false;

  async initialize(context: common.Context): Promise<void> {
    this.context = context;
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREFS_NAME });
      this.enabled = String(await this.prefs.get('enabled', '0')) === '1';
      this.intervalDays = Number(await this.prefs.get('intervalDays', 7)) || 7;
      this.passphrase = String(await this.prefs.get('passphrase', ''));
      this.lastAt = Number(await this.prefs.get('lastAt', 0)) || 0;
      this.history = this.parseHistory(String(await this.prefs.get('history', '[]')));
      this.status = this.enabled ? '已开启，等待下次备份' : '未开启';
      if (this.enabled && this.due() && this.passphrase.length >= 4) {
        void this.run();
      }
    } catch (error) {
      console.warn('[DuskGlow] auto backup preferences unavailable: ' + (error as Error).message);
    }
  }

  private parseHistory(raw: string): AutoBackupRecord[] {
    try {
      const items = JSON.parse(raw) as AutoBackupRecord[];
      return Array.isArray(items) ? items.filter((item: AutoBackupRecord) =>
        item && Number.isFinite(item.at) && typeof item.name === 'string').slice(0, MAX_HISTORY) : [];
    } catch (_) { return []; }
  }

  private due(): boolean {
    return this.lastAt <= 0 || Date.now() - this.lastAt >= Math.max(1, this.intervalDays) * 86400000;
  }

  private async save(): Promise<void> {
    if (!this.prefs) { return; }
    try {
      await this.prefs.put('enabled', this.enabled ? '1' : '0');
      await this.prefs.put('intervalDays', this.intervalDays);
      await this.prefs.put('passphrase', this.passphrase);
      await this.prefs.put('lastAt', this.lastAt);
      await this.prefs.put('history', JSON.stringify(this.history));
      await this.prefs.flush();
    } catch (error) {
      console.warn('[DuskGlow] auto backup save failed: ' + (error as Error).message);
    }
  }

  async configure(enabled: boolean, intervalDays: number, passphrase: string): Promise<void> {
    this.enabled = enabled;
    this.intervalDays = Math.max(1, Math.min(30, Math.round(intervalDays) || 7));
    this.passphrase = passphrase;
    await this.save();
    this.status = enabled ? (this.passphrase.length >= 4 ? '已开启' : '请设置至少 4 位口令') : '未开启';
  }

  /** Creates one AES-256-GCM encrypted snapshot and prunes older ones. */
  async run(): Promise<boolean> {
    if (this.running || !this.context || this.passphrase.length < 4) { return false; }
    this.running = true;
    this.status = '正在自动备份…';
    let archive = '';
    try {
      const directory = `${this.context.filesDir}/auto-backups`;
      if (!fs.accessSync(directory)) { await fs.mkdir(directory, true); }
      archive = await LibraryBackup.create(this.context);
      const plain = await LocalFiles.read(archive, LibraryBackup.maximum);
      const sealed = await BackupCipher.encrypt(plain, this.passphrase);
      const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
      const name = `DuskGlow-${stamp}.zip.enc`;
      await LocalFiles.write(`${directory}/${name}`, sealed, false);
      this.lastAt = Date.now();
      const record: AutoBackupRecord = { at: this.lastAt, name: name, bytes: sealed.byteLength };
      const next: AutoBackupRecord[] = [record];
      for (const item of this.history) { next.push(item); }
      this.history = next.slice(0, MAX_HISTORY);
      await this.prune(directory);
      await this.save();
      this.status = `自动备份完成 · ${new Date(this.lastAt).toLocaleTimeString()}`;
      return true;
    } catch (error) {
      this.status = (error as Error).message || '自动备份失败，本地数据未受影响';
      return false;
    } finally {
      if (archive && fs.accessSync(archive)) { await fs.unlink(archive); }
      this.running = false;
    }
  }

  private async prune(directory: string): Promise<void> {
    const keep = new Set(this.history.map((item: AutoBackupRecord) => item.name));
    try {
      const files = await fs.listFile(directory);
      for (const file of files) {
        if (!file.endsWith('.zip.enc') || keep.has(file)) { continue; }
        await fs.unlink(`${directory}/${file}`);
      }
    } catch (error) {
      console.warn('[DuskGlow] auto backup prune skipped: ' + (error as Error).message);
    }
  }
}
