//
//  VCamDecoder.m —— 私有协议解包 + VideoToolbox H.264 硬解 + AAC ASC 管理
//  独立实现，无授权模块
//

#import "VCamDecoder.h"
#import "VCamProtocol.h"
#import "VCamFrameStore.h"
#import <VideoToolbox/VideoToolbox.h>

@implementation VCamDecoder {
    NSMutableData *_buffer;              // TCP 粘包缓冲
    VTDecompressionSessionRef _vtSession;
    CMFormatDescriptionRef _videoFmtDesc;
    NSData *_sps, *_pps;
    BOOL _configReady;
    uint32_t _expectSeq;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _buffer = [NSMutableData data];
        [self reset];
    }
    return self;
}

- (void)reset {
    _expectSeq = 0;
    if (_vtSession) {
        VTDecompressionSessionInvalidate(_vtSession);
        CFRelease(_vtSession);
        _vtSession = NULL;
    }
    if (_videoFmtDesc) {
        CFRelease(_videoFmtDesc);
        _videoFmtDesc = NULL;
    }
    _sps = nil; _pps = nil;
    _configReady = NO;
}

// ---------- 入口：把收到的 TCP 数据追加进来并拆包 ----------
- (void)feedBytes:(const uint8_t *)bytes length:(NSUInteger)len {
    [_buffer appendBytes:bytes length:len];
    const uint8_t *p = _buffer.bytes;
    NSUInteger total = _buffer.length;
    NSUInteger off = 0;

    while (total - off >= sizeof(VCamPacketHeader)) {
        VCamPacketHeader hdr;
        memcpy(&hdr, p + off, sizeof(hdr));
        // 校验 magic（网络序，直接比字节）
        if (memcmp(hdr.magic, VCAM_MAGIC, 4) != 0) {
            // 错位，丢弃 1 字节重新同步
            off += 1;
            continue;
        }
        uint16_t version = CFSwapInt16BigToHost(hdr.version);
        if (version != VCAM_VERSION) { off += 1; continue; }

        uint32_t payloadSize = CFSwapInt32BigToHost(hdr.payloadSize);
        if (payloadSize > VCAM_MAX_PAYLOAD) {
            NSLog(@"[VCAM][DEC] payload too large %u, resync", payloadSize);
            off += 1;
            continue;
        }
        NSUInteger need = sizeof(VCamPacketHeader) + payloadSize;
        if (total - off < need) break;   // 包未收全

        uint16_t type = CFSwapInt16BigToHost(hdr.type);
        uint32_t seq  = CFSwapInt32BigToHost(hdr.seq);
        uint64_t pts  = CFSwapInt64BigToHost(hdr.pts);
        const uint8_t *payload = p + off + sizeof(VCamPacketHeader);

        (void)seq; // 序号连续性仅用于统计，这里不强制

        switch (type) {
            case VCamTypeSPSPPS:
                [self handleSPSPPS:payload length:payloadSize];
                break;
            case VCamTypeASC:
                NSLog(@"[VCAM][DEC] AAC ASC %lu bytes", (unsigned long)(unsigned)payloadSize);
                break;
            case VCamTypeVideo:
                [self handleVideo:payload length:payloadSize pts:pts];
                break;
            case VCamTypeAudio:
                [self handleAudio:payload length:payloadSize pts:pts];
                break;
            case VCamTypeCtrl:
                NSLog(@"[VCAM][DEC] ctrl: %.*s", (int)payloadSize, payload);
                break;
            default:
                break;
        }
        off += need;
    }

    // 保留未消费的尾字节
    if (off > 0) {
        [_buffer replaceBytesInRange:NSMakeRange(0, off) withBytes:NULL length:0];
    }
}

// ---------- SPS/PPS（AVCC：4字节长度前缀） ----------
- (void)handleSPSPPS:(const uint8_t *)data length:(NSUInteger)len {
    NSMutableArray *paramSets = [NSMutableArray array];
    NSUInteger i = 0;
    while (i + 4 <= len) {
        uint32_t n = CFSwapInt32BigToHost(*(const uint32_t *)(data + i));
        if (n == 0 || i + 4 + n > len) break;
        NSData *nal = [NSData dataWithBytes:data + i + 4 length:n];
        [paramSets addObject:nal];
        uint8_t type = ((const uint8_t *)nal.bytes)[0] & 0x1F;
        if (type == 7) self.sps = nal;
        if (type == 8) self.pps = nal;
        i += 4 + n;
    }
    if (self.sps && self.pps) {
        [self setupVTWithParamSets:paramSets];
        NSLog(@"[VCAM][DEC] video config ok (%lu bytes)", (unsigned long)(unsigned)len);
    }
}

- (void)setupVTWithParamSets:(NSArray<NSData *> *)sets {
    if (_vtSession) {
        VTDecompressionSessionInvalidate(_vtSession);
        CFRelease(_vtSession);
        _vtSession = NULL;
    }
    if (_videoFmtDesc) { CFRelease(_videoFmtDesc); _videoFmtDesc = NULL; }

    const uint8_t *paramPointers[16];
    size_t paramSizes[16];
    NSUInteger count = MIN(sets.count, 16);
    for (NSUInteger k = 0; k < count; k++) {
        paramPointers[k] = ((NSData *)sets[k]).bytes;
        paramSizes[k]   = ((NSData *)sets[k]).length;
    }
    OSStatus st = CMVideoFormatDescriptionCreateFromH264ParameterSets(
        kCFAllocatorDefault, (size_t)count, paramPointers, paramSizes, 4, &_videoFmtDesc);
    if (st != noErr) {
        NSLog(@"[VCAM][DEC] format desc fail %d", (int)st);
        return;
    }

    NSDictionary *attrs = @{
        (__bridge id)kCVPixelBufferPixelFormatTypeKey:
            @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange),
    };
    VTDecompressionOutputCallbackRecord cb = { VTOutputCallback, (__bridge void *)self };
    st = VTDecompressionSessionCreate(kCFAllocatorDefault, _videoFmtDesc,
                                      NULL, (__bridge CFDictionaryRef)attrs, &cb, &_vtSession);
    if (st != noErr) {
        NSLog(@"[VCAM][DEC] VT session fail %d", (int)st);
        return;
    }
    _configReady = YES;
}

// ---------- 视频帧 ----------
- (void)handleVideo:(const uint8_t *)data length:(NSUInteger)len pts:(uint64_t)pts {
    if (!_configReady || !_vtSession) return;

    // payload 是 AVCC NALU（前 4 字节长度），H.264 码流本身已是 AVCC，
    // VT 要求 NALU 长度前缀为 4 字节，直接用即可。
    CMBlockBufferRef blockBuf = NULL;
    OSStatus st = CMBlockBufferCreateWithMemoryBlock(
        kCFAllocatorDefault, (void *)data, len, kCFAllocatorNull,
        NULL, 0, len, 0, &blockBuf);
    if (st != noErr) return;

    CMSampleBufferRef sbuf = NULL;
    CMSampleTimingInfo timing = {
        .duration = CMTimeMake(1, 30),
        .presentationTimeStamp = CMTimeMake((int64_t)pts, 1000000000),
        .decodeTimeStamp = kCMTimeInvalid,
    };
    size_t sampleSize = len;
    st = CMSampleBufferCreateReady(kCFAllocatorDefault, blockBuf, _videoFmtDesc,
                                   1, 1, &timing, 1, &sampleSize, &sbuf);
    CFRelease(blockBuf);
    if (st != noErr || !sbuf) return;

    VTDecodeFrameFlags flags = kVTDecodeFrame_EnableAsynchronousDecompression;
    VTDecompressionSessionDecodeFrame(_vtSession, sbuf, flags, (void *)pts, NULL);
    CFRelease(sbuf);
}

static void VTOutputCallback(void *refCon, void *sourceFrameRefCon,
                             OSStatus status, VTDecodeInfoFlags flags,
                             CVPixelBufferRef pb, CMTime pts, CMTime duration) {
    if (status != noErr || !pb) return;
    VCamDecoder *self = (__bridge VCamDecoder *)refCon;
    uint64_t p = (uint64_t)(uintptr_t)sourceFrameRefCon;
    // 放入帧缓存
    [[VCamFrameStore shared] pushPixelBuffer:pb pts:p];
    if (self.onVideoFrame) self.onVideoFrame(pb, p);
}

// ---------- 音频帧（预留：送入 AAC 解码 / 直接注入） ----------
- (void)handleAudio:(const uint8_t *)data length:(NSUInteger)len pts:(uint64_t)pts {
    // 简化版：把 ADTS 帧包装成 CMSampleBuffer 透传。
    // 完整 AAC 解码可用 AudioConverter（见文档 5.3 节）。
    (void)data; (void)len; (void)pts;
}

- (void)dealloc {
    [self reset];
}

@end
