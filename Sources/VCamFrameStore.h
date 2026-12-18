//
//  VCamFrameStore.h —— 解码帧缓存（生产者：解码线程；消费者：相机回调线程）
//

#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>

@interface VCamFrameStore : NSObject

+ (instancetype)shared;

// 生产者放入一帧（内部会 retain，并自动释放旧帧）
- (void)pushPixelBuffer:(CVPixelBufferRef)pb pts:(uint64_t)pts;

// 消费者取最新帧（返回 +1 retain，调用方负责 Release）
- (CVPixelBufferRef)copyLatestPixelBuffer CF_RETURNS_RETAINED;
- (uint64_t)latestPTS;

// 统计
- (uint64_t)frameCount;
- (BOOL)hasFrame;

@end
