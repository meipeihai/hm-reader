import { image } from '@kit.ImageKit';
import { LocalFiles } from '../files/LocalFiles';

/**
 * Reads a user-picked image, bounds its size and re-encodes it into a portable
 * app-private file, so a temporary picker URI never has to stay valid after the
 * picker closes. Mirrors the cover pipeline but lets callers pick format/edge.
 */
export class ImageAssets {
  static readonly maximumBytes: number = 20 * 1024 * 1024;

  static async normalize(uri: string, maxEdge: number, format: string, quality: number): Promise<ArrayBuffer> {
    const bytes = await LocalFiles.read(uri, ImageAssets.maximumBytes);
    const source = image.createImageSource(bytes);
    if (!source) { throw new Error('这张图片无法读取，请更换图片'); }
    try {
      const info = await source.getImageInfo();
      const width = info.size.width;
      const height = info.size.height;
      if (width <= 0 || height <= 0 || width * height > 64 * 1024 * 1024) {
        throw new Error('图片尺寸过大，请换一张小一点的图片');
      }
      const scale = Math.min(1, maxEdge / Math.max(width, height));
      const pixels = await source.createPixelMap({ desiredSize: {
        width: Math.max(1, Math.round(width * scale)), height: Math.max(1, Math.round(height * scale))
      } });
      const packer = image.createImagePacker();
      try {
        return await packer.packing(pixels, { format, quality });
      } finally { await packer.release(); await pixels.release(); }
    } catch (error) {
      throw new Error((error as Error).message || '这张图片无法读取，请更换图片');
    } finally { await source.release(); }
  }
}
