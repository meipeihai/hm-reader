/** Keep in sync with AppScope/app.json5; verified by release regression. */
export class AppInfo {
  static readonly appId: string = 'com.duskglow.reader';
  static readonly versionName: string = '1.0.0';
  static readonly versionCode: number = 100;
  static readonly developerName: string = 'harmony-reader 个人自用修改版（基于元知 Origo X 鸿蒙开源版）';
  static readonly upstreamName: string = '元知（Origo X）鸿蒙原生开源版';
  static readonly upstreamAuthor: string = 'miloquinn';
  static readonly upstreamRepoLabel: string = 'miloquinn/origo-x-harmonyos';
  static readonly openSourceRepoUrl: string = 'https://github.com/miloquinn/origo-x-harmonyos';
  static readonly openSourceIssuesUrl: string = 'https://github.com/miloquinn/origo-x-harmonyos/issues';
  static readonly openSourceLicense: string = 'GNU AGPLv3（AGPL-3.0-only）';
  static readonly bundledFonts: string = '霞鹜文楷 Lite、Noto Serif SC（SIL OFL 1.1）';
  static readonly personalEditionNotice: string = '本应用为个人自用修改版，非官方发行版，与上游作者及官方渠道无隶属、合作或授权关系。';
  static readonly openSourceSummary: string = '本应用为基于元知（Origo X）鸿蒙开源版的个人自用修改版，依 AGPL-3.0-only 开源。';
}
