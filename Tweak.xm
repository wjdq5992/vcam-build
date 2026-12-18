//
//  Tweak.xm —— 注入入口（Theos）
//  逆向复刻版：功能对齐 Cam_v3 / VCamTang，完全去除授权服务器
//  无卡密 / 无设备指纹 / 无 P-256 签名 / 无联网验证 / 无 license cache
//

#import "VCamStreamConfig.h"
#import "VCamStreamPipeline.h"
#import "VCamVideoHook.h"
#import "VCamAudioHook.h"
#import "VCamSessionHook.h"
#import "VCamStillImageHook.h"
#import "VCamPreviewHijack.h"
#import "VCamFloatingPanel.h"

static void VCAMStartup() {
    NSLog(@"[VCAM][BOOT] target=douyin build=rebuild-no-license bundle=%@",
          [[NSBundle mainBundle] bundleIdentifier]);

    // 1) 加载配置（纯功能项）
    [[VCamStreamConfig shared] load];

    // 2) 安装 Hook：视频 / 音频 / 会话 / 拍照
    [VCamVideoHook install];
    [VCamAudioHook install];
    [VCamSessionHook install];
    [VCamStillImageHook install];

    // 3) 启动流管线（USB 优先 / RTSP 回退 / 本地源）
    [[VCamStreamPipeline shared] start];

    // 4) 启动预览劫持 + 悬浮面板
    [[VCamPreviewHijack shared] start];
    [[VCamFloatingPanel shared] show];

    NSLog(@"[VCAM][BOOT] ready: inject=%d source=%@ port=%lu",
          [VCamStreamConfig shared].enabled,
          [[VCamStreamPipeline shared] sourceTitle],
          (unsigned long)[VCamStreamConfig shared].port);
}

%ctor {
    // 只注入抖音，延迟到 RunLoop 让 UI 框架就绪
    dispatch_async(dispatch_get_main_queue(), ^{
        VCAMStartup();
    });
}
