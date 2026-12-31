/** Extended publication metadata shown on the book detail page. */
export interface BookMetadata {
  publisher: string;
  language: string;
  description: string;
  identifier: string;
  series: string;
  date: string;
  fixedLayout: boolean;
}

export function emptyBookMetadata(): BookMetadata {
  return { publisher: '', language: '', description: '', identifier: '', series: '', date: '', fixedLayout: false };
}

export function hasBookMetadata(metadata: BookMetadata | undefined): boolean {
  if (!metadata) { return false; }
  return metadata.publisher.length > 0 || metadata.language.length > 0 || metadata.description.length > 0 ||
    metadata.identifier.length > 0 || metadata.series.length > 0 || metadata.date.length > 0 || metadata.fixedLayout;
}
