//
//  VCamAudioStore.h —— 音频帧环形缓存（对齐原版 VCamAudioStore）
//  生产者：解码线程；消费者：音频 Hook 回调线程
//

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>

@interface VCamAudioStore : NSObject

+ (instancetype)shared;

// 放入解码后的 PCM sampleBuffer（内部 retain）
- (void)pushSampleBuffer:(CMSampleBufferRef)sbuf;

// 取一帧（返回 +1 retain，调用方 Release）；无数据返回 NULL
- (CMSampleBufferRef)copyNextSampleBuffer CF_RETURNS_RETAINED;
- (BOOL)hasAudio;

// 环形缓冲统计
- (NSUInteger)bufferedFrames;
- (void)reset;

@end
