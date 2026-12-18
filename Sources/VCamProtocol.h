//
//  VCamProtocol.h —— USB 私有协议定义（逆向对齐原版 Cam_v3 / VCU1）
//  纯功能实现，无任何授权/卡密/设备指纹/联网验证
//

#ifndef VCamProtocol_h
#define VCamProtocol_h

#include <stdint.h>

// 24 字节固定头，网络序（大端）
//   原版魔数经逆向确认为 "VCU1"（出现在 USB config 日志段）
#define VCAM_MAGIC      "VCU1"
#define VCAM_VERSION    1

typedef NS_ENUM(uint16_t, VCamPacketType) {
    VCamTypeSPSPPS = 1,   // H.264 SPS+PPS（AVCC 4字节长度前缀）
    VCamTypeASC    = 2,   // AAC AudioSpecificConfig
    VCamTypeVideo  = 3,   // 视频帧（AVCC NALU）
    VCamTypeAudio  = 4,   // AAC 帧
    VCamTypeCtrl   = 5,   // 控制帧 START/STOP
};

typedef struct __attribute__((packed)) {
    char      magic[4];
    uint16_t  version;
    uint16_t  type;
    uint32_t  seq;        // 原版日志 [GAP] expected/got 依据此字段
    uint32_t  payloadSize;
    uint64_t  pts;        // 单调时钟纳秒，用于 AVSync
} VCamPacketHeader;   // sizeof == 24

#define VCAM_MAX_PAYLOAD  (4 * 1024 * 1024)

#endif /* VCamProtocol_h */
