import { AutoBackup, AutoBackupRecord } from '../../core/backup/AutoBackup';
import { Palette, Radius, Size, Spacing, Type } from '../../core/theme/Tokens';
import { SectionHeader } from '../../core/widgets/list/SectionHeader';
import { SettingsGroup } from '../../core/widgets/list/SettingsGroup';
import { SettingsToggleRow } from '../../core/widgets/list/SettingsToggleRow';

/** Periodic encrypted local snapshots with a rolling 5-version history. */
@ComponentV2
export struct AutoBackupPanel {
  @Local store: AutoBackup = AutoBackup.shared;
  @Local draftPass: string = AutoBackup.shared.passphrase;
  @Local draftDays: number = AutoBackup.shared.intervalDays;
  @Local dirty: boolean = false;

  private async apply(enabled: boolean): Promise<void> {
    await this.store.configure(enabled, this.draftDays, this.draftPass);
    this.dirty = false;
  }

  build() {
    Column({ space: Spacing.sm }) {
      SectionHeader({ title: '自动备份' })
      SettingsGroup() {
        SettingsToggleRow({
          title: '定期自动备份',
          subtitle: '加密保存至应用私有目录，保留最近 5 份',
          checked: this.store.enabled, showDivider: true,
          onToggle: (isOn: boolean) => { void this.apply(isOn); }
        })
        Column({ space: Spacing.xs }) {
          Row({ space: Spacing.sm }) {
            Text('间隔（天）').fontSize(Type.label).fontColor(Palette.textSecondary)
            TextInput({ text: `${this.draftDays}` })
              .width(80).height(Size.minimumTouch).backgroundColor(Palette.surfaceAlt)
              .borderRadius(Radius.iconBadge).onChange((value: string) => {
                const parsed = Number(value);
                this.draftDays = Number.isFinite(parsed) && parsed > 0 ? Math.min(30, parsed) : 7;
                this.dirty = true;
              })
            Button('保存').buttonStyle(ButtonStyleMode.TEXTUAL).fontSize(Type.label).fontColor(Palette.accent)
              .onClick(() => { void this.apply(this.store.enabled); })
          }.width('100%')
          Text('自动备份口令（至少 4 位）').fontSize(Type.label).fontColor(Palette.textSecondary)
          TextInput({ placeholder: '用于加密自动备份', text: this.draftPass })
            .type(InputType.Password)
            .width('100%').height(Size.minimumTouch).backgroundColor(Palette.surfaceAlt)
            .borderRadius(Radius.iconBadge).onChange((value: string) => { this.draftPass = value; this.dirty = true; })
          Button('立即备份').buttonStyle(ButtonStyleMode.NORMAL).backgroundColor(Palette.surfaceAlt)
            .fontColor(Palette.textPrimary).width('100%').height(Size.minimumTouch)
            .enabled(!this.store.status.startsWith('正在') && this.draftPass.length >= 4)
            .onClick(() => { void this.apply(true).then(() => this.store.run()); })
          Text(this.store.status).fontSize(Type.caption).fontColor(Palette.textSecondary).width('100%')
          ForEach(this.store.history, (item: AutoBackupRecord) => {
            Row() {
              Text(new Date(item.at).toLocaleString()).fontSize(Type.caption)
                .fontColor(Palette.textSecondary).layoutWeight(1).maxLines(1)
              Text(`${Math.round(item.bytes / 1024)} KB`).fontSize(Type.caption).fontColor(Palette.textSecondary)
            }.width('100%')
          }, (item: AutoBackupRecord) => item.name)
        }.width('100%').padding(Spacing.lg).alignItems(HorizontalAlign.Start)
      }
    }.width('100%')
  }
}
