import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';

const TAG = 'ImageOptimizer';

export interface OptimizeOptions {
  maxEdge: number;
  quality: number;
}

export const DEFAULT_OPTIMIZE_OPTIONS: OptimizeOptions = {
  maxEdge: 1920,
  quality: 80,
};

/**
 * 照片优化：按最长边等比缩放后以 JPEG 重新编码。
 * 原图 buffer 由相机 PhotoOutput 提供，处理完成后由调用方决定持久化方式。
 */
export async function optimizePhoto(source: ArrayBuffer, options: OptimizeOptions = DEFAULT_OPTIMIZE_OPTIONS): Promise<ArrayBuffer> {
  let imageSource: image.ImageSource | undefined = undefined;
  let pixelMap: image.PixelMap | undefined = undefined;
  let packer: image.ImagePacker | undefined = undefined;
  try {
    imageSource = image.createImageSource(source);
    const info: image.ImageInfo = imageSource.getImageInfoSync();
    const maxSide: number = Math.max(info.size.width, info.size.height);
    let scale: number = 1;
    if (maxSide > options.maxEdge && maxSide > 0) {
      scale = options.maxEdge / maxSide;
    }
    pixelMap = await imageSource.createPixelMap();
    if (scale < 1) {
      await pixelMap.scale(scale, scale);
    }
    packer = image.createImagePacker();
    return await packer.packing(pixelMap, { format: 'image/jpeg', quality: options.quality });
  } catch (error) {
    const err: BusinessError = error as BusinessError;
    console.error(`${TAG} optimizePhoto failed, code=${err.code}, message=${err.message}`);
    return source;
  } finally {
    try {
      packer?.release();
    } catch (error) {
      console.error(`${TAG} packer release failed`);
    }
    try {
      pixelMap?.release();
    } catch (error) {
      console.error(`${TAG} pixelMap release failed`);
    }
    try {
      imageSource?.release();
    } catch (error) {
      console.error(`${TAG} imageSource release failed`);
    }
  }
}
