#ifndef OSETGmAdapterSupport_h
#define OSETGmAdapterSupport_h

#import <BUAdSDK/BUAdSDK.h>
#import <OSETSDK/OSETSDK.h>
#import <dispatch/dispatch.h>

@protocol OSETGmSplashDismissing <NSObject>
- (void)interceptSplashadView;
@end

static inline NSDictionary *OSETGmLoadingExt(NSInteger price) {
    // -1 表示价格不可用，不把它伪造成有效的竞价价格。
    return price < 0 ? @{} : @{BUMMediaAdLoadingExtECPM : [NSString stringWithFormat:@"%ld", (long)price]};
}

static inline void OSETGmDismissSplash(OSETSplashAd *ad, UIView *bottomView) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ OSETGmDismissSplash(ad, bottomView); });
        return;
    }
    ad.delegate = nil;
    @try {
        // 既有 SDK 的拦截入口未放在公开头文件中；必须先检查能力。
        // 该入口负责阻止尚未执行的 show，具体渠道视图的清理由 SDK 实现负责。
        if ([ad respondsToSelector:@selector(interceptSplashadView)]) {
            [(id<OSETGmSplashDismissing>)ad interceptSplashadView];
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
    [bottomView removeFromSuperview];
}

#endif
