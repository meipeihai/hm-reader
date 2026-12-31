import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { CloudSyncConfig } from '../../core/sync/CloudSyncModel';
import { CloudSyncService } from '../../core/sync/CloudSyncService';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { SettingsToggleRow } from '../../core/widgets/list/SettingsToggleRow';

/** Optional WebDAV sync panel. Off by default; uploads only AES-256-GCM encrypted metadata. */
@ComponentV2
export struct CloudSyncPanel {
  @Local store: CloudSyncService = CloudSyncService.shared;
  @Local draftUrl: string = '';
  @Local draftUser: string = '';
  @Local draftPass: string = '';
  @Local dirty: boolean = false;

  aboutToAppear(): void {
    this.draftUrl = this.store.config.url;
    this.draftUser = this.store.config.username;
    this.draftPass = this.store.config.passphrase;
  }

  private async apply(): Promise<void> {
    const next = new CloudSyncConfig();
    next.url = CloudSyncConfig.normalizeUrl(this.draftUrl);
    next.username = this.draftUser.trim();
    next.passphrase = this.draftPass;
    next.enabled = this.store.config.enabled && CloudSyncConfig.valid(next);
    next.autoSync = this.store.config.autoSync;
    next.lastSyncAt = this.store.config.lastSyncAt;
    next.deviceId = this.store.config.deviceId;
    await this.store.configure(next);
    this.dirty = false;
    if (!next.url) { this.store.status = '请填写有效的 WebDAV 地址'; }
    else if (next.passphrase.length < 4) { this.store.status = '同步口令至少 4 位'; }
  }

  private async toggle(enabled: boolean): Promise<void> {
    const next = CloudSyncConfig.copy(this.store.config);
    next.url = CloudSyncConfig.normalizeUrl(this.draftUrl);
    next.username = this.draftUser.trim();
    next.passphrase = this.draftPass;
    next.enabled = enabled && CloudSyncConfig.valid(next);
    await this.store.configure(next);
    if (enabled && !next.enabled) { this.store.status = '请先填写 WebDAV 地址与至少 4 位同步口令'; }
  }

  build() {
    Column({ space: Spacing.sm }) {
      SectionHeader({ title: '云同步（可选）' })
      SettingsGroup() {
        SettingsToggleRow({
          title: '开启 WebDAV 云同步',
          subtitle: '默认关闭；仅同步进度、书签、笔记与排版，不上传书籍原文',
          checked: this.store.config.enabled, showDivider: true,
          onToggle: (isOn: boolean) => { void this.toggle(isOn); }
        })
        Column({ space: Spacing.xs }) {
          Text('WebDAV 地址').fontSize(Type.label).fontColor(Palette.textSecondary)
          TextInput({ placeholder: 'https://example.com/dav/', text: this.draftUrl })
            .width('100%').height(Size.minimumTouch).backgroundColor(Palette.surfaceAlt)
            .borderRadius(Radius.iconBadge).onChange((value: string) => { this.draftUrl = value; this.dirty = true; })
          Text('账号（可选）').fontSize(Type.label).fontColor(Palette.textSecondary)
          TextInput({ placeholder: 'WebDAV 用户名', text: this.draftUser })
            .width('100%').height(Size.minimumTouch).backgroundColor(Palette.surfaceAlt)
            .borderRadius(Radius.iconBadge).onChange((value: string) => { this.draftUser = value; this.dirty = true; })
          Text('加密口令（至少 4 位）').fontSize(Type.label).fontColor(Palette.textSecondary)
          TextInput({ placeholder: '用于 AES-256-GCM 加密同步文件', text: this.draftPass })
            .type(InputType.Password)
            .width('100%').height(Size.minimumTouch).backgroundColor(Palette.surfaceAlt)
            .borderRadius(Radius.iconBadge).onChange((value: string) => { this.draftPass = value; this.dirty = true; })
          Row({ space: Spacing.sm }) {
            if (this.dirty) {
              Button('保存配置').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt)
                .fontColor(Palette.textPrimary).layoutWeight(1).height(Size.minimumTouch)
                .onClick(() => { void this.apply(); })
            }
            Button('立即同步').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.accent)
              .fontColor(Palette.onAccent).layoutWeight(1).height(Size.minimumTouch)
              .enabled(!this.store.busy && this.store.config.enabled)
              .onClick(() => { void this.store.syncNow(); })
          }.width('100%')
          Text(this.store.status).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
          if (this.store.lastError) {
            Text(this.store.lastError).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
          }
        }.width('100%').padding(Spacing.lg).alignItems(HorizontalAlign.Start)
      }
      Text('关闭时应用完全离线；同步冲突按最近修改时间合并，网络失败不影响本地阅读。')
        .fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%').lineHeight(Type.headline)
    }.width('100%')
  }
}
