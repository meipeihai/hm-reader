export enum ReaderMode {
  Scroll = 'scroll',
  Horizontal = 'horizontalSlide',
  Cover = 'coverSlide',
  Simulation = 'simulation'
}

export function readerMode(value: string): ReaderMode {
  if (value === ReaderMode.Horizontal) { return ReaderMode.Horizontal; }
  if (value === ReaderMode.Cover) { return ReaderMode.Cover; }
  if (value === ReaderMode.Simulation) { return ReaderMode.Simulation; }
  return ReaderMode.Scroll;
}
