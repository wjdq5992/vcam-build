# VCam Tweak — 逆向复刻版（去授权），功能对齐 Cam_v3 / VCamTang
# 编译环境：Mac + Theos + iOS SDK

export TARGET = iphone:clang:16.5:14.0
export ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = VCam

VCam_FILES = Tweak.xm \
             Sources/VCamStreamConfig.m \
             Sources/VCamFrameStore.m \
             Sources/VCamAudioStore.m \
             Sources/VCamDecoder.m \
             Sources/VCamAACDecoder.m \
             Sources/VCamVideoSampleProcessor.m \
             Sources/VCamUSBPuller.m \
             Sources/VCamRTSPPuller.m \
             Sources/VCamLocalPlayer.m \
             Sources/VCamStreamPipeline.m \
             Sources/VCamVideoHook.m \
             Sources/VCamAudioHook.m \
             Sources/VCamSessionHook.m \
             Sources/VCamStillImageHook.m \
             Sources/VCamPreviewHijack.m \
             Sources/VCamFloatingPanel.m

VCam_FRAMEWORKS = Foundation AVFoundation CoreMedia CoreVideo VideoToolbox \
                  UIKit QuartzCore CoreImage ImageIO Accelerate AudioToolbox MobileCoreServices

VCam_CFLAGS = -fobjc-arc -Wno-unused-parameter -Wno-deprecated-declarations -Wno-error -I./Sources

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 Aweme 2>/dev/null; echo '[VCAM] 请重新打开抖音'"
