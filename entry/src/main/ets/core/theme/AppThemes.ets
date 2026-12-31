/**
 * Switchable application (chrome) themes. Reading-page palettes live in ReaderThemes.ets,
 * so changing the app theme never changes the low-distraction reading background.
 * Each theme ships a dark and a light variant of the same semantic tokens.
 */
export class AppThemeColors {
  readonly bg: string;
  readonly surface: string;
  readonly surfaceAlt: string;
  readonly accent: string;
  readonly accentSoft: string;
  readonly textPrimary: string;
  readonly textSecondary: string;
  readonly textTertiary: string;
  readonly hairline: string;
  readonly cardBorder: string;
  readonly cardShadow: string;
  readonly segmentTrack: string;
  readonly glassTint: string;
  readonly heatmap: string[];
  readonly tintGreen: string;
  readonly tintGreenSoft: string;
  readonly tintAmber: string;
  readonly tintAmberSoft: string;
  readonly tintPurple: string;
  readonly tintPurpleSoft: string;
  readonly tintNeutralSoft: string;
  readonly tintWarningSoft: string;
  readonly glowA: string;
  readonly glowB: string;
  readonly glowC: string;
  readonly glowOrb: string;
  readonly glowDeep: string;
  readonly neonBorder: string;
  readonly neonGlow: string;
  readonly blueTop: string;
  readonly blueBottom: string;
  readonly onAccent: string;
  readonly danger: string;
  readonly dangerSoft: string;

  constructor(bg: string, surface: string, surfaceAlt: string, accent: string, accentSoft: string,
    textPrimary: string, textSecondary: string, textTertiary: string, hairline: string,
    cardBorder: string, cardShadow: string, segmentTrack: string, glassTint: string, heatmap: string[],
    tintGreen: string, tintGreenSoft: string, tintAmber: string, tintAmberSoft: string,
    tintPurple: string, tintPurpleSoft: string, tintNeutralSoft: string, tintWarningSoft: string,
    glowA: string, glowB: string, glowC: string, glowOrb: string, glowDeep: string,
    neonBorder: string, neonGlow: string, blueTop: string, blueBottom: string,
    onAccent: string, danger: string, dangerSoft: string) {
    this.bg = bg; this.surface = surface; this.surfaceAlt = surfaceAlt;
    this.accent = accent; this.accentSoft = accentSoft;
    this.textPrimary = textPrimary; this.textSecondary = textSecondary; this.textTertiary = textTertiary;
    this.hairline = hairline; this.cardBorder = cardBorder; this.cardShadow = cardShadow;
    this.segmentTrack = segmentTrack; this.glassTint = glassTint; this.heatmap = heatmap;
    this.tintGreen = tintGreen; this.tintGreenSoft = tintGreenSoft;
    this.tintAmber = tintAmber; this.tintAmberSoft = tintAmberSoft;
    this.tintPurple = tintPurple; this.tintPurpleSoft = tintPurpleSoft;
    this.tintNeutralSoft = tintNeutralSoft; this.tintWarningSoft = tintWarningSoft;
    this.glowA = glowA; this.glowB = glowB; this.glowC = glowC; this.glowOrb = glowOrb; this.glowDeep = glowDeep;
    this.neonBorder = neonBorder; this.neonGlow = neonGlow;
    this.blueTop = blueTop; this.blueBottom = blueBottom;
    this.onAccent = onAccent; this.danger = danger; this.dangerSoft = dangerSoft;
  }
}

export class AppTheme {
  readonly id: string;
  readonly label: string;
  readonly detail: string;
  readonly swatch: string;
  readonly dark: AppThemeColors;
  readonly light: AppThemeColors;

  constructor(id: string, label: string, detail: string, swatch: string,
    dark: AppThemeColors, light: AppThemeColors) {
    this.id = id; this.label = label; this.detail = detail; this.swatch = swatch;
    this.dark = dark; this.light = light;
  }

  colors(dark: boolean): AppThemeColors { return dark ? this.dark : this.light; }

  static readonly all: AppTheme[] = [
    new AppTheme('duskGlow', '暮色电光', '深靛蓝与紫粉霓虹', '#7C3AED',
      new AppThemeColors('#0A0B1B', '#141730', '#1E2246', '#C084FC', '#2AC084FC', '#F3F0FF', '#B5AED6', '#9A94C2',
        '#2A2C52', '#3D7C4DFF', '#4D000000', '#262A50', '#99121630',
        ['#1E2242', '#37296B', '#6D3CC7', '#B14AE8', '#F472B6'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#C084FC', '#2AC084FC', '#1C7C4DFF', '#26FB7185',
        '#4F46E5', '#7C3AED', '#D946EF', '#F472B6', '#0A0B1B', '#66C084FC', '#3DC084FC', '#4F46E5', '#7C3AED', '#1B0B2E', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F6F4FF', '#FFFFFF', '#EDEAF9', '#7C3AED', '#1A7C3AED', '#1B1735', '#5F5880', '#6B6590',
        '#E3DFF2', '#247C3AED', '#120C0824', '#E8E4F6', '#CCF6F4FF',
        ['#EBE7F7', '#DDD2FA', '#BFA6F6', '#9B6DF0', '#7C3AED'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#7C3AED', '#1A7C3AED', '#0D1B1735', '#18E11D48',
        '#4F46E5', '#7C3AED', '#D946EF', '#F472B6', '#0A0B1B', '#667C3AED', '#3D7C3AED', '#4F46E5', '#7C3AED', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('auroraMint', '极光青柠', '深海青与薄荷荧光', '#14B8A6',
      new AppThemeColors('#06171A', '#0C262B', '#12363C', '#5EEAD4', '#2A5EEAD4', '#E9FFFB', '#A8D3CE', '#83B3AE',
        '#1C4147', '#3D5EEAD4', '#4D000000', '#17383D', '#990C262B',
        ['#12363C', '#155B58', '#1D8F7E', '#3FC5A9', '#A7F3D0'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#67E8F9', '#2A67E8F9', '#1C4ADE80', '#26FB7185',
        '#0E7490', '#14B8A6', '#2DD4BF', '#99F6E4', '#06171A', '#665EEAD4', '#3D5EEAD4', '#0E7490', '#14B8A6', '#052E2A', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F0FDFA', '#FFFFFF', '#DCF5F0', '#0B7F73', '#1A0B7F73', '#122E2B', '#4B6E69', '#4F726E',
        '#D6ECE7', '#240F9F8F', '#12082024', '#DDF1EC', '#CCF0FDFA',
        ['#E3F5F1', '#C5ECE3', '#8EDBCB', '#4FC3AC', '#0F9F8F'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#0E9BB0', '#1A0E9BB0', '#0D122E2B', '#18E11D48',
        '#0E7490', '#14B8A6', '#2DD4BF', '#99F6E4', '#06171A', '#660F9F8F', '#3D0F9F8F', '#0E7490', '#14B8A6', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('sakuraNeon', '霓虹樱粉', '暮紫底色与樱粉光晕', '#EC4899',
      new AppThemeColors('#180C20', '#28142F', '#3A1C42', '#F9A8D4', '#2AF9A8D4', '#FFF0FA', '#D6B0CD', '#B28FAC',
        '#45264E', '#3DF9A8D4', '#4D000000', '#3A2142', '#9928142F',
        ['#3A1C42', '#5A2355', '#8C3475', '#C0529A', '#F9A8D4'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#F0ABFC', '#2AF0ABFC', '#1CF9A8D4', '#26FB7185',
        '#9D174D', '#DB2777', '#F472B6', '#FBCFE8', '#180C20', '#66F9A8D4', '#3DF9A8D4', '#9D174D', '#DB2777', '#3D0F2A', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#FFF5FA', '#FFFFFF', '#FCE7F1', '#BE1B64', '#1ABE1B64', '#3B1730', '#7A5570', '#785468',
        '#F4DCE8', '#24DB2777', '#12082024', '#F7E5EE', '#CCFFF5FA',
        ['#FBE7F0', '#F6C9DE', '#EE9EC2', '#E26DA6', '#DB2777'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#C026D3', '#1AC026D3', '#0D3B1730', '#18E11D48',
        '#9D174D', '#DB2777', '#F472B6', '#FBCFE8', '#180C20', '#66DB2777', '#3DDB2777', '#9D174D', '#DB2777', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('amberInk', '琥珀墨金', '墨黑暖金与落日橘', '#F59E0B',
      new AppThemeColors('#15110D', '#241C15', '#33271C', '#FBBF24', '#2AFBBF24', '#FFF7E8', '#D8C3A5', '#B09C82',
        '#3E3022', '#3DFBBF24', '#4D000000', '#332719', '#99241C15',
        ['#33271C', '#523A1F', '#7A5322', '#B57A22', '#FBBF24'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#FCD34D', '#2AFCD34D', '#1CFBBF24', '#26FB7185',
        '#B45309', '#F59E0B', '#F97316', '#FDE68A', '#15110D', '#66FBBF24', '#3DFBBF24', '#B45309', '#F59E0B', '#2B1D03', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F7F3EA', '#FFFFFF', '#F0EADD', '#96652A', '#1A96652A', '#2B2115', '#635646', '#6F6250',
        '#E9E0CD', '#2496652A', '#12082024', '#F0E9DB', '#CCFFFFFF',
        ['#EFE7D5', '#EADAB9', '#E0C28C', '#C99855', '#96652A'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#A16207', '#1AA16207', '#0D2E2113', '#18E11D48',
        '#B45309', '#F59E0B', '#F97316', '#FDE68A', '#15110D', '#66B45309', '#3DB45309', '#B45309', '#F59E0B', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('oceanSlate', '远山青蓝', '深海蓝与晴空青光', '#0EA5E9',
      new AppThemeColors('#08131C', '#0F2330', '#173340', '#7DD3FC', '#2A7DD3FC', '#EAF6FF', '#A9C6D6', '#8FB0C1',
        '#1F3E4E', '#3D7DD3FC', '#4D000000', '#173340', '#990F2330',
        ['#173340', '#1B5266', '#227B96', '#3FA8C4', '#7DD3FC'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#7DD3FC', '#2A7DD3FC', '#1C7DD3FC', '#26FB7185',
        '#0369A1', '#0284C7', '#0EA5E9', '#7DD3FC', '#08131C', '#667DD3FC', '#3D7DD3FC', '#0369A1', '#0284C7', '#042231', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F1F8FC', '#FFFFFF', '#E2EFF7', '#075985', '#1A075985', '#0B2432', '#42616F', '#4E6C79',
        '#D6E7F0', '#240EA5E9', '#12082024', '#E4F0F7', '#CCFFFFFF',
        ['#E2EFF7', '#C6E2F0', '#93C9E3', '#4E9CC4', '#075985'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#0284C7', '#1A0284C7', '#0D0B2432', '#18E11D48',
        '#0369A1', '#0284C7', '#0EA5E9', '#7DD3FC', '#08131C', '#660EA5E9', '#3D0EA5E9', '#0369A1', '#0284C7', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('verdantInk', '竹青纸墨', '竹影青与松烟墨', '#16A34A',
      new AppThemeColors('#0B1710', '#14261A', '#1C3524', '#86EFAC', '#2A86EFAC', '#EBFBEF', '#A8CDB2', '#8FB69B',
        '#254530', '#3D86EFAC', '#4D000000', '#1C3524', '#9914261A',
        ['#1C3524', '#275A38', '#357F4C', '#56B474', '#86EFAC'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#86EFAC', '#2A86EFAC', '#1C86EFAC', '#26FB7185',
        '#166534', '#16A34A', '#4ADE80', '#86EFAC', '#0B1710', '#6686EFAC', '#3D86EFAC', '#166534', '#16A34A', '#0A2A16', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F3F8F2', '#FFFFFF', '#E4F0E2', '#2F6B3B', '#1A2F6B3B', '#132A18', '#49644D', '#547058',
        '#D9E8D6', '#2416A34A', '#12082024', '#E6F1E3', '#CCFFFFFF',
        ['#E4F0E2', '#CBE6C5', '#A6D19B', '#6AA969', '#2F6B3B'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#16A34A', '#1A16A34A', '#0D132A18', '#18E11D48',
        '#166534', '#16A34A', '#4ADE80', '#86EFAC', '#0B1710', '#6616A34A', '#3D16A34A', '#166534', '#16A34A', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('violetDusk', '暮紫星河', '紫罗兰夜色与星辉柔光', '#8B5CF6',
      new AppThemeColors('#150F24', '#201833', '#2A2140', '#C4B5FD', '#2AC4B5FD', '#F5F0FF', '#CFC0E8', '#B7A7D6',
        '#342950', '#3DC4B5FD', '#4D000000', '#2A2140', '#99201833',
        ['#2A2140', '#3B2E63', '#57428F', '#8B6FD1', '#C4B5FD'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#C4B5FD', '#2AC4B5FD', '#1CC4B5FD', '#26FB7185',
        '#6D28D9', '#8B5CF6', '#C4B5FD', '#DDD6FE', '#150F24', '#668B5CF6', '#3D8B5CF6', '#6D28D9', '#8B5CF6', '#150F24', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F7F4FE', '#FFFFFF', '#EBE5F9', '#5B21B6', '#1A5B21B6', '#231A3D', '#5A4C78', '#665887',
        '#E2DAF3', '#248B5CF6', '#12082024', '#EEE9F8', '#CCFFFFFF',
        ['#EBE5F9', '#D9CFF1', '#B8A6E4', '#8B6FD1', '#5B21B6'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#7C3AED', '#1A7C3AED', '#0D231A3D', '#18E11D48',
        '#6D28D9', '#8B5CF6', '#C4B5FD', '#DDD6FE', '#150F24', '#668B5CF6', '#3D8B5CF6', '#6D28D9', '#8B5CF6', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('coralPaper', '珊瑚暖砂', '暖砂纸面与珊瑚橘', '#FB7185',
      new AppThemeColors('#231513', '#33201C', '#3D2923', '#FFB4A2', '#2AFFB4A2', '#FFF3ED', '#DFC0B3', '#CEA99B',
        '#4A322A', '#3DFFB4A2', '#4D000000', '#3D2923', '#9933201C',
        ['#3D2923', '#5A352C', '#8A4C3C', '#C77A62', '#FFB4A2'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#FFB4A2', '#2AFFB4A2', '#1CFFB4A2', '#26FB7185',
        '#9F3D2E', '#E2654C', '#FB923C', '#FFB4A2', '#231513', '#66FB7185', '#3DFB7185', '#9F3D2E', '#E2654C', '#301A15', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#FFF6F1', '#FFFFFF', '#FBE7DD', '#A63A24', '#1AA63A24', '#33201A', '#715149', '#7E5D53',
        '#F1D9CD', '#24FB7185', '#12082024', '#FCEEE6', '#CCFFFFFF',
        ['#FBE7DD', '#F4D1C0', '#E9AE95', '#CC7958', '#A63A24'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#E2654C', '#1AE2654C', '#0D33201A', '#18E11D48',
        '#9F3D2E', '#E2654C', '#FB923C', '#FFB4A2', '#231513', '#66FB7185', '#3DFB7185', '#9F3D2E', '#E2654C', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('indigoPorcelain', '靛青瓷', '靛蓝釉色与瓷白微光', '#6366F1',
      new AppThemeColors('#10132A', '#191E3A', '#232A4C', '#A5B4FC', '#2AA5B4FC', '#EFF1FF', '#BFC6EA', '#AAB2D9',
        '#2E3760', '#3DA5B4FC', '#4D000000', '#232A4C', '#99191E3A',
        ['#232A4C', '#313C70', '#45549C', '#7183D8', '#A5B4FC'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#A5B4FC', '#2AA5B4FC', '#1CA5B4FC', '#26FB7185',
        '#3730A3', '#4F46E5', '#818CF8', '#A5B4FC', '#10132A', '#666366F1', '#3D6366F1', '#3730A3', '#4F46E5', '#10132A', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F4F5FF', '#FFFFFF', '#E7EAFC', '#3730A3', '#1A3730A3', '#1B2050', '#4C5488', '#596294',
        '#D9DEF5', '#246366F1', '#12082024', '#EAEDFC', '#CCFFFFFF',
        ['#E7EAFC', '#CDD3F7', '#A6B0ED', '#7280D6', '#3730A3'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#4F46E5', '#1A4F46E5', '#0D1B2050', '#18E11D48',
        '#3730A3', '#4F46E5', '#818CF8', '#A5B4FC', '#10132A', '#666366F1', '#3D6366F1', '#3730A3', '#4F46E5', '#FFFFFF', '#B3261E', '#1FB3261E'))
,

    new AppTheme('forestMoss', '森苔晨雾', '苔藓森绿与暖阳微光', '#3F7D5A',
      new AppThemeColors('#0C1510', '#15221A', '#1D3024', '#8FD6A0', '#2A8FD6A0', '#EFFAF0', '#B4CEB9', '#9DBBA3',
        '#27402F', '#3D8FD6A0', '#4D000000', '#1F3326', '#9915221A',
        ['#1D3024', '#2C5138', '#3F7A50', '#5EA96F', '#8FD6A0'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#A7F3D0', '#2AA7F3D0', '#1C8FD6A0', '#26FB7185',
        '#166534', '#15803D', '#22C55E', '#A3E635', '#0C1510', '#668FD6A0', '#3D8FD6A0', '#166534', '#15803D', '#0A1F10', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F4F7EF', '#FFFFFF', '#E7F0E1', '#2F6B3F', '#1A2F6B3F', '#15251A', '#4A6250', '#566C5B',
        '#D7E5D2', '#243F7D5A', '#12082024', '#E5EFDF', '#CCF4F7EF',
        ['#E3F0DC', '#C7E1BC', '#9DCB8C', '#6BA765', '#2F6B3F'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#3F7D5A', '#1A3F7D5A', '#0D15251A', '#18E11D48',
        '#166534', '#15803D', '#22C55E', '#A3E635', '#0C1510', '#663F7D5A', '#3D3F7D5A', '#166534', '#15803D', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('berryCream', '莓果奶霜', '莓红奶油与甜香柔光', '#D1477A',
      new AppThemeColors('#1A0E14', '#2A1620', '#3A1E2C', '#F9A8C0', '#2AF9A8C0', '#FFF0F5', '#DDB6C6', '#C9A2B3',
        '#4A2838', '#3DF9A8C0', '#4D000000', '#3B202D', '#992A1620',
        ['#3A1E2C', '#5C2B41', '#8C3E5E', '#C0567E', '#F9A8C0'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#F0ABFC', '#2AF0ABFC', '#1CF9A8C0', '#26FB7185',
        '#9D174D', '#DB2777', '#FB7185', '#FDA4AF', '#1A0E14', '#66F9A8C0', '#3DF9A8C0', '#9D174D', '#DB2777', '#3D0F1A', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#FFF4F7', '#FFFFFF', '#FCE4EC', '#B32354', '#1AB32354', '#33121F', '#73495A', '#7D5364',
        '#F1D3DE', '#24B32354', '#12082024', '#F8E1E9', '#CCFFF4F7',
        ['#FBE3EB', '#F6C4D5', '#EE9DB8', '#DE6F96', '#B32354'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#DB2777', '#1ADB2777', '#0D33121F', '#18E11D48',
        '#9D174D', '#DB2777', '#FB7185', '#FDA4AF', '#1A0E14', '#66B32354', '#3DB32354', '#9D174D', '#DB2777', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('seaGlass', '海盐琉璃', '海盐浅蓝与贝壳珠光', '#2B8FA3',
      new AppThemeColors('#081820', '#102730', '#183742', '#7FD8E8', '#2A7FD8E8', '#EDFBFF', '#A9CDD6', '#98BCC6',
        '#22434F', '#3D7FD8E8', '#4D000000', '#1B3C48', '#99102730',
        ['#183742', '#1F5A6B', '#2B8A9E', '#4FB8C9', '#7FD8E8'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#A5F3FC', '#2AA5F3FC', '#1C7FD8E8', '#26FB7185',
        '#0E7490', '#06B6D4', '#67E8F9', '#A5F3FC', '#081820', '#667FD8E8', '#3D7FD8E8', '#0E7490', '#06B6D4', '#04222A', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F0FAFC', '#FFFFFF', '#DEF2F6', '#0B6B7A', '#1A0B6B7A', '#0B2A33', '#3F6570', '#4C727D',
        '#D2E8EE', '#240B6B7A', '#12082024', '#DFF0F4', '#CCF0FAFC',
        ['#DDF2F7', '#BFE5EE', '#93D3E1', '#5FB6CB', '#0B6B7A'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#0891B2', '#1A0891B2', '#0D0B2A33', '#18E11D48',
        '#0E7490', '#06B6D4', '#67E8F9', '#A5F3FC', '#081820', '#660B6B7A', '#3D0B6B7A', '#0E7490', '#06B6D4', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('mochaLatte', '黑巧拿铁', '黑巧咖啡与奶泡暖棕', '#9A6A42',
      new AppThemeColors('#14100C', '#221A13', '#30251B', '#E8C39E', '#2AE8C39E', '#FFF6EC', '#D6C0AA', '#C4AF99',
        '#3D2E22', '#3DE8C39E', '#4D000000', '#31261B', '#99221A13',
        ['#30251B', '#4E3A28', '#7A5A3C', '#B08758', '#E8C39E'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#FCD34D', '#2AFCD34D', '#1CE8C39E', '#26FB7185',
        '#78350F', '#B45309', '#D97706', '#FCD34D', '#14100C', '#66E8C39E', '#3DE8C39E', '#78350F', '#B45309', '#2B1D0C', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#FAF5EF', '#FFFFFF', '#F1E8DC', '#7A4A1E', '#1A7A4A1E', '#2B1E12', '#6A5440', '#725D49',
        '#E8DCCB', '#247A4A1E', '#12082024', '#EFE5D7', '#CCFAF5EF',
        ['#F0E5D6', '#E3D0B7', '#D1B48E', '#BC9464', '#7A4A1E'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#A16207', '#1AA16207', '#0D2B1E12', '#18E11D48',
        '#78350F', '#B45309', '#D97706', '#FCD34D', '#14100C', '#667A4A1E', '#3D7A4A1E', '#78350F', '#B45309', '#FFFFFF', '#B3261E', '#1FB3261E')),

    new AppTheme('wisteriaMist', '紫藤雾霭', '紫藤薄雾与薰衣草灰', '#8B78C7',
      new AppThemeColors('#141020', '#201A33', '#2C2545', '#C9B8FF', '#2AC9B8FF', '#F4F0FF', '#C6BCE4', '#B3A9D3',
        '#382F55', '#3DC9B8FF', '#4D000000', '#2D2648', '#99201A33',
        ['#2C2545', '#42376B', '#5F4F99', '#8B78C7', '#C9B8FF'],
        '#4ADE80', '#204ADE80', '#FBBF24', '#20FBBF24', '#DDD6FE', '#2ADDD6FE', '#1CC9B8FF', '#26FB7185',
        '#5B21B6', '#7C3AED', '#A78BFA', '#C4B5FD', '#141020', '#66C9B8FF', '#3DC9B8FF', '#5B21B6', '#7C3AED', '#1B1236', '#FF8A93', '#33FF8A93'),
      new AppThemeColors('#F8F5FF', '#FFFFFF', '#EEE9FA', '#5B3BB5', '#1A5B3BB5', '#211B38', '#5B5278', '#655C85',
        '#E4DDF3', '#245B3BB5', '#12082024', '#ECE6F8', '#CCF8F5FF',
        ['#ECE6F9', '#DAD0F3', '#C0B0EA', '#9E88DA', '#5B3BB5'],
        '#0FA968', '#160FA968', '#D97706', '#16D97706', '#7C3AED', '#1A7C3AED', '#0D211B38', '#18E11D48',
        '#5B21B6', '#7C3AED', '#A78BFA', '#C4B5FD', '#141020', '#665B3BB5', '#3D5B3BB5', '#5B21B6', '#7C3AED', '#FFFFFF', '#B3261E', '#1FB3261E'))
  ];

  static resolve(id: string): AppTheme {
    return AppTheme.all.find((theme: AppTheme) => theme.id === id) ?? AppTheme.all[0];
  }
}

/** First-launch and one-time UI refresh resolve old neon defaults to the paper-ink default. */
export function initialAppThemeId(stored: string, refreshed: boolean): string {
  return AppTheme.resolve(!refreshed && (stored === '' || stored === 'duskGlow') ? 'amberInk' : stored).id;
}
