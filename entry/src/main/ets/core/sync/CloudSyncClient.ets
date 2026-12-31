// core/sync/CloudSyncClient.ets — the only HTTP entrance in DuskGlowReader.
// Used exclusively by the optional, user-enabled WebDAV cloud sync.
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { CloudSyncConfig } from './CloudSyncModel';

/** Minimal WebDAV GET/PUT client with Basic Auth and a fixed endpoint. */
export class CloudSyncClient {
  private static readonly TIMEOUT_MS: number = 15000;

  private static auth(config: CloudSyncConfig): string {
    const raw = `${config.username}:${config.passphrase}`;
    const encoded = new util.TextEncoder().encodeInto(raw);
    return `Basic ${new util.Base64Helper().encodeToStringSync(encoded)}`;
  }

  private static request(config: CloudSyncConfig, method: http.RequestMethod, body?: string): Promise<http.HttpResponse> {
    const endpoint = CloudSyncConfig.endpoint(config.url);
    if (!endpoint) { return Promise.reject(new Error('请填写有效的 WebDAV 地址')); }
    const client = http.createHttp();
    const header: Record<string, string> = {
      'Authorization': CloudSyncClient.auth(config),
      'Content-Type': 'application/octet-stream'
    };
    if (config.username) { header['Authorization'] = CloudSyncClient.auth(config); }
    return client.request(endpoint, {
      method: method,
      header: header,
      extraData: body,
      connectTimeout: CloudSyncClient.TIMEOUT_MS,
      readTimeout: CloudSyncClient.TIMEOUT_MS
    }).finally(() => { client.destroy(); });
  }

  /** Returns the stored base64 envelope, or '' when the remote file does not exist yet. */
  static async download(config: CloudSyncConfig): Promise<string> {
    try {
      const response = await CloudSyncClient.request(config, http.RequestMethod.GET);
      if (response.responseCode === 404) { return ''; }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`云端读取失败（${response.responseCode}）`);
      }
      return typeof response.result === 'string' ? response.result.trim() : '';
    } catch (error) {
      const message = (error as Error).message ?? '';
      if (message.includes('404')) { return ''; }
      throw new Error(`无法连接 WebDAV：${message || '网络不可用'}`);
    }
  }

  static async upload(config: CloudSyncConfig, base64: string): Promise<void> {
    const response = await CloudSyncClient.request(config, http.RequestMethod.PUT, base64);
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(`云端写入失败（${response.responseCode}）`);
    }
  }
}
