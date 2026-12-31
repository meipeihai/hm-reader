import { Radius } from '../../../core/theme/Tokens';
import { PaperThemePicker } from '../../../core/widgets/theme/PaperThemePicker';
import { ReaderSettingsCard } from './ReaderSettingsCard';

/**
 * Reading-settings entry for the unified app theme. The editor itself is shared with
 * "外观与主题", so presets, custom swatches and follow-reading-theme stay in sync.
 */
@ComponentV2
export struct PaperThemePanel {
  build() {
    ReaderSettingsCard({ radius: Radius.card - 4 }) {
      PaperThemePicker()
    }
  }
}
