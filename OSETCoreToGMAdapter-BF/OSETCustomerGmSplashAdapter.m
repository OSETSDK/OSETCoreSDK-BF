//
//  OSETCustomerGmSplashAdapter.m
//  BUADDemo
//
//  Created by Shens on 5/3/2025.
//  Copyright © 2025 bytedance. All rights reserved.
//

#import "OSETCustomerGmSplashAdapter.h"
#import "OSETGmAdapterSupport.h"
@interface OSETCustomerGmSplashAdapter ()<OSETSplashAdDelegate>

@property (nonatomic, strong) OSETSplashAd *splashAd;

@property (nonatomic, strong) UIView *customBottomView;
@property (nonatomic, assign) BOOL dismissed;
@property (nonatomic, assign) BOOL showing;
@property (nonatomic, assign) BOOL visible;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) BOOL awaitingCloseAfterFailure;

@end
@implementation OSETCustomerGmSplashAdapter


- (BUMMediatedAdStatus)mediatedAdStatus {
    BUMMediatedAdStatus status = BUMMediatedAdStatusUnknown;
    status.valid = self.splashAd.isAdValid ? BUMMediatedAdStatusValueSure : BUMMediatedAdStatusValueDeny;
    return status;
}

- (void)dismissSplashAd {
    self.dismissed = YES;
    self.showing = NO;
    OSETSplashAd *ad = self.splashAd;
    UIView *bottomView = self.customBottomView;
    self.splashAd = nil;
    self.customBottomView = nil;
    OSETGmDismissSplash(ad, bottomView);
}

/// 创建与本次请求关联的开屏对象。
- (OSETSplashAd *)newSplashAdWithSlotID:(NSString *)slotID window:(UIWindow *)window bottomView:(UIView *)bottomView {
    return [[OSETSplashAd alloc] initWithSlotId:slotID window:window bottomView:bottomView];
}

/// 底部视图在加载、展示时都会被 Core 复制，两次都要保持透明。
- (void)loadSplashAdWithSlotID:(nonnull NSString *)slotID andParameter:(nonnull NSDictionary *)parameter {

    [self dismissSplashAd];
    self.dismissed = NO;
    self.visible = NO;
    self.finished = NO;
    self.awaitingCloseAfterFailure = NO;
    id bottomView = parameter[BUMAdLoadingParamSPCustomBottomView];
    self.customBottomView = [bottomView isKindOfClass:[UIView class]] ? bottomView : nil;
    self.customBottomView.backgroundColor = UIColor.clearColor;

    UIWindow *window = self.bridge.viewControllerForPresentingModalView.view.window;
    if (!window) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) {
                continue;
            }
            for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
                if (candidate.isKeyWindow) { window = candidate; break; }
            }
            if (window) { break; }
        }
        id<UIApplicationDelegate> delegate = UIApplication.sharedApplication.delegate;
        if (!window && [delegate respondsToSelector:@selector(window)]) { window = delegate.window; }
    }
    self.splashAd = [self newSplashAdWithSlotID:slotID window:window bottomView:self.customBottomView];
    self.splashAd.delegate = self;
    [self.splashAd loadSplashAd];
}

- (void)showSplashAdInWindow:(nonnull UIWindow *)window parameter:(nonnull NSDictionary *)parameter {
    
    if (!self.dismissed && !self.finished && self.splashAd.isAdValid && window) {
        if (self.showing) {
            return;
        }
        self.showing = YES;
        self.customBottomView.backgroundColor = UIColor.clearColor;
        // 使用展示时的窗口，不继续沿用加载阶段的 keyWindow。
        [self.splashAd showSplashAdWithWindow:window bottomView:self.customBottomView];
    }else{
        NSError * error = [[NSError alloc]initWithDomain:@"广告未加载成功或已失效" code:72000 userInfo:@{NSLocalizedDescriptionKey:[NSString stringWithFormat:@"OSETBU"]}];
        [self.bridge splashAdDidShowFailed:self error:error];
    }
}
#pragma mark OSETSplashAdDelegate
- (void)splashDidReceiveSuccess:(nonnull id)splashAd slotId:(nonnull NSString *)slotId {
    if (splashAd != self.splashAd || self.dismissed || self.finished) { return; }
    // 加载广告成功
    NSInteger price = self.splashAd.eCPM;
    [self.bridge splashAd:self didLoadWithExt:OSETGmLoadingExt(price)];
}
- (void)splashLoadToFailed:(nonnull id)splashAd error:(nonnull NSError *)error {
    if (splashAd != self.splashAd || self.dismissed || self.finished) { return; }
    self.finished = YES;
    if (self.showing) {
        [self.bridge splashAdDidShowFailed:self error:error];
    } else {
        [self.bridge splashAd:self didLoadFailWithError:error ext:@{}];
    }
}

- (void)splashDidClick:(nonnull id)splashAd {
    if (self.dismissed || self.finished) { return; }
    [self.bridge splashAdDidClick:self];
}
/// 开屏将要关闭
- (void)splashWillClose:(id)splashAd{
}
/// Core 的点击和关闭回调可能传渠道对象，关闭时保留原有的类型参数。
- (void)splashDidClose:(nonnull id)splashAd {
    if (self.dismissed || !self.showing || (self.finished && !self.awaitingCloseAfterFailure)) { return; }
    self.awaitingCloseAfterFailure = NO;
    self.finished = YES;
    [self.bridge splashAdDidClose:self withType:BUSplashAdCloseType_Unknow];
}
- (void)splashAdExposured:(id)splashAd{
    if (splashAd != self.splashAd || self.dismissed || self.finished || !self.showing || self.visible) { return; }
    self.visible = YES;
    [self.bridge splashAdWillVisible:self];
}
- (void)splashAdExposuredToFailed:(id)splashAd error:(NSError *)error {
    if (splashAd != self.splashAd || self.dismissed || self.finished) { return; }
    // Core 在已有展示控制器时会继续发送真实关闭，仅放行一次该事件。
    self.awaitingCloseAfterFailure = self.showing;
    self.finished = YES;
    [self.bridge splashAdDidShowFailed:self error:error];
}
- (void)didReceiveBidResult:(BUMMediaBidResult *)result {
    // 沿用 7.0.4.2 的行为。加载时提供报价，外层胜败不再转给 Core。
    (void)result;
}
- (void)dealloc {
    OSETGmDismissSplash(_splashAd, _customBottomView);
}
@end
