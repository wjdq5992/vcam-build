//
//  VCamAACDecoder.h —— AAC 解码（AudioConverter，对齐原版 VCamAACDecoder）
//  把 ADTS/AAC 帧解码为 PCM，包装成 CMSampleBuffer 供音频注入
//

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>

@interface VCamAACDecoder : NSObject

// 用 AudioSpecificConfig 配置解码器（2 字节 ASC）
- (BOOL)configureWithASC:(NSData *)asc error:(NSError **)error;

// 解一帧裸 AAC（不含 ADTS 头），返回 PCM sampleBuffer（+1 retain）
- (CMSampleBufferRef)decodeFrame:(NSData *)frame
                              pts:(uint64_t)ptsNs
                            error:(NSError **)error CF_RETURNS_RETAINED;

@property (nonatomic, readonly) BOOL isConfigured;
@property (nonatomic, readonly) UInt32 sampleRate;
@property (nonatomic, readonly) UInt32 channels;

- (void)reset;

@end
