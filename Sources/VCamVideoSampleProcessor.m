//
//  VCamVideoSampleProcessor.m —— 视频帧镜像/旋转处理
//  输出与目标尺寸/格式一致的 buffer；纯内存逐平面处理，无外部图像库依赖
//

#import "VCamVideoSampleProcessor.h"

@implementation VCamVideoSampleProcessor

// 判断是否为 420 双平面格式
static BOOL isBiPlanar(OSType fmt) {
    return fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ||
           fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
}

+ (BOOL)renderSource:(CVPixelBufferRef)src
          intoBuffer:(CVPixelBufferRef)dst
      rotationDegrees:(NSInteger)degrees
            mirrored:(BOOL)mirrored {
    if (!src || !dst) return NO;
    OSType fmt = CVPixelBufferGetPixelFormatType(src);
    if (fmt != CVPixelBufferGetPixelFormatType(dst)) return NO;

    size_t sw = CVPixelBufferGetWidth(src), sh = CVPixelBufferGetHeight(src);
    size_t dw = CVPixelBufferGetWidth(dst), dh = CVPixelBufferGetHeight(dst);
    BOOL quarter = (degrees == 90 || degrees == 270);
    BOOL sizeOK = quarter ? (dw == sh && dh == sw) : (dw == sw && dh == sh);
    if (!sizeOK) return NO;

    CVPixelBufferLockBaseAddress(src, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(dst, 0);

    NSUInteger planes = isBiPlanar(fmt) ? 2 : 1;
    for (NSUInteger p = 0; p < planes; p++) {
        uint8_t *sbase = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(src, p);
        uint8_t *dbase = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(dst, p);
        size_t srow = CVPixelBufferGetBytesPerRowOfPlane(src, p);
        size_t drow = CVPixelBufferGetBytesPerRowOfPlane(dst, p);
        size_t spw  = CVPixelBufferGetWidthOfPlane(src, p);
        size_t sph  = CVPixelBufferGetHeightOfPlane(src, p);
        size_t dpw  = CVPixelBufferGetWidthOfPlane(dst, p);
        size_t dph  = CVPixelBufferGetHeightOfPlane(dst, p);
        // 每像素字节：Y 平面 1，UV 平面 2；BGRA 单平面 4
        size_t bpp = 1;
        if (p == 1 && isBiPlanar(fmt)) bpp = 2;
        if (!isBiPlanar(fmt)) bpp = 4;
        size_t srcBytes = spw * bpp;

        if (quarter) {
            // 90/270：按目标行遍历，源按列取（转置）
            for (size_t dy = 0; dy < dph; dy++) {
                for (size_t dx = 0; dx < dpw; dx++) {
                    size_t sx, sy;
                    if (degrees == 90) { sx = (spw - 1) - dy; sy = dx; }
                    else               { sx = dy; sy = (sph - 1) - dx; }
                    if (mirrored) sx = (spw - 1) - sx;
                    const uint8_t *sp = sbase + sy*srow + sx*bpp;
                    uint8_t *dp = dbase + dy*drow + dx*bpp;
                    memcpy(dp, sp, bpp);
                }
            }
        } else {
            // 0/180：按行拷贝，180 同时反转行序；mirrored 反转列序
            for (size_t y = 0; y < MIN(sph, dph); y++) {
                size_t sy = (degrees == 180) ? (sph - 1 - y) : y;
                const uint8_t *sp = sbase + sy*srow;
                uint8_t *dp = dbase + y*drow;
                if (mirrored) {
                    for (size_t x = 0; x < MIN(spw, dpw); x++) {
                        size_t sidx = (spw - 1 - x) * bpp;
                        memcpy(dp + x*bpp, sp + sidx, bpp);
                    }
                } else {
                    memcpy(dp, sp, MIN(srcBytes, drow));
                }
            }
        }
    }

    CVPixelBufferUnlockBaseAddress(src, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(dst, 0);
    return YES;
}

+ (CVPixelBufferRef)processedBufferFrom:(CVPixelBufferRef)src
                         rotationDegrees:(NSInteger)degrees
                               mirrored:(BOOL)mirrored {
    if (!src) return NULL;
    size_t sw = CVPixelBufferGetWidth(src), sh = CVPixelBufferGetHeight(src);
    BOOL quarter = (degrees == 90 || degrees == 270);
    size_t dw = quarter ? sh : sw;
    size_t dh = quarter ? sw : sh;
    OSType fmt = CVPixelBufferGetPixelFormatType(src);
    size_t bytesPerRow = (fmt == kCVPixelFormatType_32BGRA) ? dw*4 : dw;  // 供参考

    NSDictionary *attrs = @{
        (__bridge id)kCVPixelBufferPixelFormatTypeKey: @(fmt),
    };
    CVPixelBufferRef dst = NULL;
    if (CVPixelBufferCreate(kCFAllocatorDefault, dw, dh, fmt,
                            (__bridge CFDictionaryRef)attrs, &dst) != kCVReturnSuccess) {
        return NULL;
    }
    if (![self renderSource:src intoBuffer:dst rotationDegrees:degrees mirrored:mirrored]) {
        CVPixelBufferRelease(dst);
        return NULL;
    }
    (void)bytesPerRow;
    return dst;  // +1 retain，调用方负责释放
}

@end
