/** Named, reusable typography presets that can be applied to any book. */
export interface ReaderLayoutTemplate {
  id: string;
  name: string;
  layout: string;
  createdAt: number;
}

export const MAX_LAYOUT_TEMPLATES: number = 12;

export function makeLayoutTemplate(name: string, layout: string): ReaderLayoutTemplate {
  const clean = name.trim().slice(0, 24) || '未命名排版';
  return {
    id: `tpl-${Date.now().toString(36)}-${Math.floor(Math.random() * 1e6).toString(36)}`,
    name: clean, layout: layout, createdAt: Date.now()
  };
}

export function restoreLayoutTemplates(raw: string): ReaderLayoutTemplate[] {
  if (!raw) { return []; }
  const values = JSON.parse(raw) as ReaderLayoutTemplate[];
  if (!Array.isArray(values)) { return []; }
  const result: ReaderLayoutTemplate[] = [];
  for (const value of values) {
    if (!value || typeof value.id !== 'string' || typeof value.name !== 'string' ||
      typeof value.layout !== 'string' || !Number.isFinite(value.createdAt)) { continue; }
    result.push({
      id: value.id.slice(0, 64), name: value.name.slice(0, 24),
      layout: value.layout.slice(0, 4096), createdAt: value.createdAt
    });
    if (result.length >= MAX_LAYOUT_TEMPLATES) { break; }
  }
  return result;
}

export function serializeLayoutTemplates(list: ReaderLayoutTemplate[]): string {
  return JSON.stringify(list.slice(0, MAX_LAYOUT_TEMPLATES));
}
