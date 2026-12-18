//
//  VCamAACDecoder.m —— 用 AudioConverter 把 AAC 解成 PCM
//

#import "VCamAACDecoder.h"
#import <AudioToolbox/AudioToolbox.h>

@implementation VCamAACDecoder {
    AudioConverterRef _converter;
    AudioStreamBasicDescription _inASBD;
    AudioStreamBasicDescription _outASBD;
    NSData *_asc;
    UInt32 _sampleRate;
    UInt32 _channels;
}

- (instancetype)init {
    self = [super init];
    if (self) [self reset];
    return self;
}

- (BOOL)isConfigured { return _converter != NULL; }
- (UInt32)sampleRate { return _sampleRate; }
- (UInt32)channels   { return _channels; }

// 解析 ASC 前几 bit 得到采样率/声道（够用的子集）
static UInt32 parseSampleRateIndex(UInt8 idx) {
    static const UInt32 rates[] = {96000,88200,64000,48000,44100,32000,24000,22050,
                                   16000,12000,11025,8000,7350,0,0,0};
    return idx < 16 ? rates[idx] : 44100;
}

- (BOOL)configureWithASC:(NSData *)asc error:(NSError **)error {
    if (asc.length < 2) {
        if (error) *error = [NSError errorWithDomain:@"VCamAAC" code:-1
                            userInfo:@{NSLocalizedDescriptionKey:@"ASC too short"}];
        return NO;
    }
    if (_converter) { AudioConverterDispose(_converter); _converter = NULL; }
    _asc = [asc copy];

    const UInt8 *b = asc.bytes;
    UInt32 srIdx = (b[0] >> 2) & 0x0F;
    if (srIdx == 0x0F) {
        // 24bit 显式采样率
        if (asc.length >= 5) {
            srIdx = 0;
            _sampleRate = ((UInt32)b[2] << 16) | ((UInt32)b[3] << 8) | b[4];
        }
    } else {
        _sampleRate = parseSampleRateIndex(srIdx);
    }
    _channels = (b[0] & 0x01) << 2 | ((b[1] >> 6) & 0x03);  // channelConfiguration
    if (_channels == 0) _channels = 2;

    // 输入：AAC-LC
    memset(&_inASBD, 0, sizeof(_inASBD));
    _inASBD.mFormatID = kAudioFormatMPEG4AAC;
    _inASBD.mSampleRate = _sampleRate;
    _inASBD.mChannelsPerFrame = _channels;

    // 输出：交错 Float32（音频注入用）
    memset(&_outASBD, 0, sizeof(_outASBD));
    _outASBD.mFormatID = kAudioFormatLinearPCM;
    _outASBD.mFormatFlags = kLinearPCMFormatFlagIsFloat | kAudioFormatFlagIsPacked;
    _outASBD.mSampleRate = _sampleRate;
    _outASBD.mChannelsPerFrame = _channels;
    _outASBD.mBitsPerChannel = 32;
    _outASBD.mFramesPerPacket = 1;
    _outASBD.mBytesPerFrame = _channels * 4;
    _outASBD.mBytesPerPacket = _outASBD.mBytesPerFrame;

    OSStatus st = AudioConverterNew(&_inASBD, &_outASBD, &_converter);
    if (st != noErr) {
        if (error) *error = [NSError errorWithDomain:@"VCamAAC" code:st
                            userInfo:@{NSLocalizedDescriptionKey:@"AudioConverterNew failed"}];
        return NO;
    }
    // 喂 ASC
    UInt32 cookieSize = (UInt32)asc.length;
    AudioConverterSetProperty(_converter, kAudioConverterDecompressionMagicCookie,
                              cookieSize, (void *)asc.bytes);
    NSLog(@"[VCAM][AAC] configured %uHz ch=%u", (unsigned)_sampleRate, (unsigned)_channels);
    return YES;
}

// AudioConverter 输入回调
typedef struct {
    const UInt8 *data;
    UInt32 size;
    BOOL consumed;
} AACInputCtx;

static OSStatus aac_input_cb(AudioConverterRef inAudioConverter,
                             UInt32 *ioNumberDataPackets,
                             AudioBufferList *ioData,
                             AudioStreamPacketDescription **outASPD,
                             void *inData) {
    AACInputCtx *ctx = (AACInputCtx *)inData;
    if (ctx->consumed || !ctx->data || ctx->size == 0) {
        *ioNumberDataPackets = 0;
        ioData->mBuffers[0].mData = NULL;
        ioData->mBuffers[0].mDataByteSize = 0;
        return 100;  // no more data
    }
    ioData->mBuffers[0].mData = (void *)ctx->data;
    ioData->mBuffers[0].mDataByteSize = ctx->size;
    ioData->mBuffers[0].mNumberChannels = 1;
    if (outASPD) *outASPD = NULL;
    ctx->consumed = YES;
    return noErr;
}

- (CMSampleBufferRef)decodeFrame:(NSData *)frame pts:(uint64_t)ptsNs error:(NSError **)error {
    if (!_converter) {
        if (error) *error = [NSError errorWithDomain:@"VCamAAC" code:-2
                            userInfo:@{NSLocalizedDescriptionKey:@"not configured"}];
        return NULL;
    }
    // 估算输出容量：一帧 AAC 最多 2048 样本
    UInt32 framesPerPacket = 1024;
    UInt32 maxFrames = 4096;
    size_t bufSize = maxFrames * _outASBD.mBytesPerFrame;
    float *pcm = (float *)malloc(bufSize);
    if (!pcm) return NULL;

    AudioBufferList outBuf;
    outBuf.mNumberBuffers = 1;
    outBuf.mBuffers[0].mNumberChannels = _channels;
    outBuf.mBuffers[0].mDataByteSize = (UInt32)bufSize;
    outBuf.mBuffers[0].mData = pcm;

    UInt32 numPackets = 1;
    AACInputCtx ctx = { frame.bytes, (UInt32)frame.length, NO };
    OSStatus st = AudioConverterFillComplexBuffer(_converter, aac_input_cb, &ctx,
                                                  &numPackets, &outBuf, NULL);
    if (st != noErr && numPackets == 0) {
        free(pcm);
        if (error) *error = [NSError errorWithDomain:@"VCamAAC" code:st
                            userInfo:@{NSLocalizedDescriptionKey:[NSString stringWithFormat:@"decode failed %d",(int)st]}];
        return NULL;
    }

    UInt32 actualFrames = outBuf.mBuffers[0].mDataByteSize / _outASBD.mBytesPerFrame;
    (void)framesPerPacket;

    // 包装成 CMSampleBuffer
    CMBlockBufferRef block = NULL;
    CMBlockBufferCreateWithMemoryBlock(kCFAllocatorDefault, pcm,
                                       outBuf.mBuffers[0].mDataByteSize,
                                       kCFAllocatorMalloc, NULL, 0,
                                       outBuf.mBuffers[0].mDataByteSize, 0, &block);
    if (!block) { free(pcm); return NULL; }

    CMFormatDescriptionRef fmt = NULL;
    AudioStreamBasicDescription asbd = _outASBD;
    CMAudioFormatDescriptionCreate(kCFAllocatorDefault, &asbd, 0, NULL, 0, NULL, NULL, &fmt);

    CMSampleTimingInfo timing = {
        .duration = CMTimeMake(actualFrames, _sampleRate),
        .presentationTimeStamp = CMTimeMake((int64_t)ptsNs, 1000000000),
        .decodeTimeStamp = kCMTimeInvalid,
    };
    CMSampleBufferRef sbuf = NULL;
    CMSampleBufferCreateReady(kCFAllocatorDefault, block, fmt, 1, 1, &timing,
                              1, (size_t *)&actualFrames, &sbuf);
    CFRelease(block);
    if (fmt) CFRelease(fmt);
    return sbuf;  // pcm 由 kCFAllocatorMalloc 接管
}

- (void)reset {
    if (_converter) { AudioConverterDispose(_converter); _converter = NULL; }
    _asc = nil;
    _sampleRate = 44100;
    _channels = 2;
}

- (void)dealloc {
    if (_converter) AudioConverterDispose(_converter);
}

@end
