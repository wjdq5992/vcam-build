//
//  VCamVideoSampleProcessor.h —— 视频帧变换（对齐原版镜像/旋转逻辑）
//

#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>

@interface VCamVideoSampleProcessor : NSObject

// 按配置对源帧做旋转+镜像，写入目标 buffer；成功返回 YES
+ (BOOL)renderSource:(CVPixelBufferRef)src
          intoBuffer:(CVPixelBufferRef)dst
      rotationDegrees:(NSInteger)degrees
            mirrored:(BOOL)mirrored;

// 直接把源 paint 到 sampleBuffer（对齐原版 paintIntoSampleBuffer 思路）
+ (CVPixelBufferRef)processedBufferFrom:(CVPixelBufferRef)src
                         rotationDegrees:(NSInteger)degrees
                               mirrored:(BOOL)mirrored CF_RETURNS_RETAINED;

@end
