/**
 * Lets the selection toolbar start read-aloud at the selected sentence without threading
 * the aloud engine through every page surface. ReaderPage owns and registers the handler.
 */
export class ReaderSpeech {
  static playFrom: (offset: number) => void = () => {};
}
