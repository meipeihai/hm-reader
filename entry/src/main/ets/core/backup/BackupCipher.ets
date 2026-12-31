import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/**
 * Optional AES-256-GCM envelope for local backups.
 * Current layout: "DGENC2" (6 bytes) + salt (16) + PBKDF2 iterations (4, big-endian) + IV (12)
 * + ciphertext with a 16-byte auth tag appended. The key is derived with PBKDF2-HMAC-SHA256.
 * Legacy "DGENC1" files (SHA-256("dusk-backup:" + password), fixed 6+12 header) still decrypt.
 */
export class BackupCipher {
  private static readonly MAGIC: string = 'DGENC2';
  private static readonly LEGACY_MAGIC: string = 'DGENC1';
  private static readonly SALT_LENGTH: number = 16;
  private static readonly ITERATIONS: number = 210000;
  private static readonly IV_LENGTH: number = 12;
  private static readonly TAG_LENGTH: number = 16;
  private static readonly HEADER_LENGTH: number = 6 + 16 + 4 + 12;
  private static readonly LEGACY_HEADER_LENGTH: number = 6 + 12;

  static isEncrypted(bytes: ArrayBuffer): boolean {
    if (bytes.byteLength < 6) { return false; }
    const head = new Uint8Array(bytes, 0, 6);
    const text = new util.TextDecoder().decodeToString(head);
    return text === BackupCipher.MAGIC || text === BackupCipher.LEGACY_MAGIC;
  }

  private static async derive(password: string, salt: Uint8Array, iterations: number): Promise<cryptoFramework.SymKey> {
    const kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
    const spec: cryptoFramework.PBKDF2Spec = {
      algName: 'PBKDF2',
      password: new util.TextEncoder().encodeInto(password),
      salt: salt,
      iterations: iterations,
      keySize: 32
    };
    const secret = await kdf.generateSecret(spec);
    const generator = cryptoFramework.createSymKeyGenerator('AES256');
    return await generator.convertKey({ data: secret.data });
  }

  /** Legacy single-round SHA-256 derivation kept only to open pre-DGENC2 backups. */
  private static async legacyKey(password: string): Promise<cryptoFramework.SymKey> {
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: new util.TextEncoder().encodeInto(`dusk-backup:${password}`) });
    const digest = await md.digest();
    const generator = cryptoFramework.createSymKeyGenerator('AES256');
    return await generator.convertKey({ data: digest.data });
  }

  private static blob(bytes: Uint8Array): cryptoFramework.DataBlob {
    return { data: new Uint8Array(bytes) };
  }

  private static readIterations(raw: Uint8Array, offset: number): number {
    const view = new DataView(raw.buffer, raw.byteOffset + offset, 4);
    return view.getUint32(0, false);
  }

  static async encrypt(bytes: ArrayBuffer, password: string): Promise<ArrayBuffer> {
    if (password.length < 8) { throw new Error('备份口令至少 8 位'); }
    const salt = (await cryptoFramework.createRandom().generateRandom(BackupCipher.SALT_LENGTH)).data;
    const key = await BackupCipher.derive(password, salt, BackupCipher.ITERATIONS);
    const iv = (await cryptoFramework.createRandom().generateRandom(BackupCipher.IV_LENGTH)).data;
    const params: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec', iv: BackupCipher.blob(iv),
      aad: BackupCipher.blob(new Uint8Array(0)), authTag: BackupCipher.blob(new Uint8Array(BackupCipher.TAG_LENGTH))
    };
    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, key, params);
    const sealed = (await cipher.doFinal(BackupCipher.blob(new Uint8Array(bytes)))).data;
    const result = new Uint8Array(BackupCipher.HEADER_LENGTH + sealed.length);
    result.set(new util.TextEncoder().encodeInto(BackupCipher.MAGIC), 0);
    result.set(salt, 6);
    new DataView(result.buffer).setUint32(6 + BackupCipher.SALT_LENGTH, BackupCipher.ITERATIONS, false);
    result.set(iv, 6 + BackupCipher.SALT_LENGTH + 4);
    result.set(sealed, BackupCipher.HEADER_LENGTH);
    return result.buffer;
  }

  static async decrypt(bytes: ArrayBuffer, password: string): Promise<ArrayBuffer> {
    if (!BackupCipher.isEncrypted(bytes)) { throw new Error('这不是加密备份文件'); }
    const raw = new Uint8Array(bytes);
    const magic = new util.TextDecoder().decodeToString(raw.slice(0, 6));
    const legacy = magic === BackupCipher.LEGACY_MAGIC;
    const headerLength = legacy ? BackupCipher.LEGACY_HEADER_LENGTH : BackupCipher.HEADER_LENGTH;
    if (raw.length <= headerLength + BackupCipher.TAG_LENGTH) { throw new Error('加密备份已损坏'); }
    let key: cryptoFramework.SymKey;
    let ivOffset = 6;
    if (legacy) {
      key = await BackupCipher.legacyKey(password);
    } else {
      const salt = raw.slice(6, 6 + BackupCipher.SALT_LENGTH);
      const iterations = BackupCipher.readIterations(raw, 6 + BackupCipher.SALT_LENGTH);
      if (iterations < 10000 || iterations > 5000000) { throw new Error('加密备份已损坏'); }
      key = await BackupCipher.derive(password, salt, iterations);
      ivOffset = 6 + BackupCipher.SALT_LENGTH + 4;
    }
    const iv = raw.slice(ivOffset, ivOffset + BackupCipher.IV_LENGTH);
    const sealed = raw.slice(headerLength);
    const tag = sealed.slice(sealed.length - BackupCipher.TAG_LENGTH);
    const body = sealed.slice(0, sealed.length - BackupCipher.TAG_LENGTH);
    const params: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec', iv: BackupCipher.blob(iv),
      aad: BackupCipher.blob(new Uint8Array(0)), authTag: BackupCipher.blob(tag)
    };
    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, key, params);
    try {
      const plain = (await cipher.doFinal(BackupCipher.blob(body))).data;
      return plain.buffer.slice(plain.byteOffset, plain.byteOffset + plain.byteLength) as ArrayBuffer;
    } catch (_) { throw new Error('备份口令不正确或文件已损坏'); }
  }
}
