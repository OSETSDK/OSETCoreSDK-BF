#import "OSETCustomerGmNativeAdapter.h"
#import "OSETGmAdapterSupport.h"
#import "OSETCustomerGmNativeAdData.h"
#import "OSETCustomerGmNativeAdViewCreator.h"

@interface OSETCustomerGmNativeAdapter () <OSETNativeAdDelegate, OSETNativeDataAdDelegate, OSETNativeAdRendererDelegate>
@property (nonatomic, strong) OSETNativeAd *nativeAd;
@property (nonatomic, strong) OSETNativeDataAd *nativeDataAd;
@property (nonatomic, weak) UIViewController *viewController;
@property (atomic, copy) NSArray<OSETBaseView *> *expressViews;
@property (nonatomic, strong) NSMapTable<UIView *, NSValue *> *renderedSizes;
@property (atomic, copy) NSArray<OSETCustomerGmNativeAdViewCreator *> *nativeCreators;
@property (nonatomic, assign) BOOL selfRendering;
@property (nonatomic, assign) BOOL loadFinished;
@end

@implementation OSETCustomerGmNativeAdapter

- (void)clearAds {
    self.nativeAd.delegate = nil;
    self.nativeDataAd.delegate = nil;
    NSArray *creators = self.nativeCreators;
    self.nativeCreators = @[];
    self.expressViews = @[];
    self.renderedSizes = nil;
    self.nativeAd = nil;
    self.nativeDataAd = nil;
    for (OSETCustomerGmNativeAdViewCreator *creator in creators) { [creator invalidate]; }
}

// Factories keep the real loading path testable without changing production behavior.
- (OSETNativeDataAd *)newNativeDataAdWithSlotID:(NSString *)slotID size:(CGSize)size viewController:(UIViewController *)vc {
    return [[OSETNativeDataAd alloc] initWithSlotId:slotID size:size rootViewController:vc];
}
- (OSETNativeAdRenderer *)newNativeRenderer { return [OSETNativeAdRenderer new]; }
/// 在聚合 SDK 可用时创建每条广告的返回对象。
- (BUMMediatedNativeAd *)newMediatedNativeAd { return [BUMMediatedNativeAd new]; }
- (OSETNativeAd *)newNativeAdWithSlotID:(NSString *)slotID size:(CGSize)size viewController:(UIViewController *)vc {
    return [[OSETNativeAd alloc] initWithSlotId:slotID size:size rootViewController:vc];
}

- (void)loadNativeAdWithSlotID:(NSString *)slotID andSize:(CGSize)size imageSize:(CGSize)imageSize parameter:(NSDictionary *)parameter {
    [self clearAds];
    self.loadFinished = NO;
    id value = parameter[BUMAdLoadingParamExpressAdType];
    NSInteger renderType = 0;
    if (value) {
        BOOL number = [value isKindOfClass:NSNumber.class];
        BOOL string = [value isKindOfClass:NSString.class] && [@[@"0", @"1", @"2"] containsObject:value];
        if (!number && !string) { [self failLoad:[self adapterError:@"无效的信息流渲染类型"]]; return; }
        if (number && ![@[@0, @1, @2] containsObject:value]) { [self failLoad:[self adapterError:@"未知的信息流渲染类型"]]; return; }
        renderType = [value integerValue];
    }
    // 仅渲染类型为 1 时 走模板。0、缺省和 2 都沿用自渲染。
    self.selfRendering = renderType != 1;
    UIViewController *vc = self.viewController ?: self.bridge.viewControllerForPresentingModalView;
    id mute = parameter[BUMAdLoadingParamNAIsMute];
    // 保留自渲染默认音量及字符串参数，模板沿用标准版的静音默认值。
    BOOL hasMute = [mute isKindOfClass:NSNumber.class] || [mute isKindOfClass:NSString.class];
    BOOL muted = hasMute ? [mute boolValue] : !self.selfRendering;
    if (self.selfRendering) {
        self.nativeDataAd = [self newNativeDataAdWithSlotID:slotID size:size viewController:vc];
        self.nativeDataAd.delegate = self;
        self.nativeDataAd.videoMuted = muted;
        [self.nativeDataAd loadAdData];
    } else {
        self.nativeAd = [self newNativeAdWithSlotID:slotID size:size viewController:vc];
        self.nativeAd.delegate = self;
        self.nativeAd.videoMuted = muted;
        [self.nativeAd loadAdData];
    }
}

- (NSError *)adapterError:(NSString *)message {
    return [NSError errorWithDomain:@"OSETGroMoreNativeAdapter" code:72002 userInfo:@{NSLocalizedDescriptionKey: message}];
}
- (void)failLoad:(NSError *)error {
    if (self.loadFinished) { return; }
    self.loadFinished = YES;
    [self.bridge nativeAd:self didLoadFailWithError:error];
}

/// 每条有效素材都持有独立的渲染器。无效素材不占用返回数组和价格数组的位置。
- (void)nativeDataAdLoadSuccessWithNative:(id)nativeDataAd nativeDataObjects:(NSArray<OSETNativeDataAdObject *> *)objects {
    OSETNativeDataAd *loadedAd = self.nativeDataAd;
    if (!self.selfRendering || nativeDataAd != loadedAd || !loadedAd || self.loadFinished) { return; }
    NSMutableArray *creators = [NSMutableArray array];
    NSMutableArray *ads = [NSMutableArray array];
    NSMutableArray *exts = [NSMutableArray array];
    for (OSETNativeDataAdObject *data in ([objects isKindOfClass:NSArray.class] ? objects : @[])) {
        if (![data isKindOfClass:OSETNativeDataAdObject.class] || !data.isAdValid) { continue; }
        OSETCustomerGmNativeAdData *material = [[OSETCustomerGmNativeAdData alloc] initWithDataObject:data];
        if (!data.isVideoAd && !material.imageList.count) { continue; }
        BUMMediatedNativeAd *ad = [self newMediatedNativeAd];
        if (!ad) { continue; }
        OSETNativeAdRenderer *renderer = [self newNativeRenderer];
        OSETCustomerGmNativeAdViewCreator *creator = [[OSETCustomerGmNativeAdViewCreator alloc]
            initWithDataObject:data loadedAd:loadedAd renderer:renderer];
        if (data.isVideoAd && ![renderer.mediaView isKindOfClass:UIView.class]) {
            [creator invalidate];
            continue;
        }
        renderer.delegate = self;
        creator.viewController = self.viewController ?: self.bridge.viewControllerForPresentingModalView;
        ad.data = material;
        ad.viewCreator = creator;
        ad.view = [UIView new];
        // 以 renderer 作为 聚合平台回传的原始对象，注册和曝光事件都用它匹配。
        ad.originMediatedNativeAd = renderer;
        [creators addObject:creator];
        [ads addObject:ad];
        [exts addObject:OSETGmLoadingExt(data.eCPM)];
    }
    if (!ads.count) {
        [self failLoad:[self adapterError:@"自渲染广告没有可用素材"]];
        return;
    }
    // 聚合平台可能在成功回调内同步注册视图。
    self.nativeCreators = creators.copy;
    self.loadFinished = YES;
    [self.bridge nativeAd:self didLoadWithNativeAds:ads.copy exts:exts.copy];
}
- (void)nativeDataAdFailedToLoad:(id)nativeDataAd error:(NSError *)error {
    if (self.selfRendering && nativeDataAd == self.nativeDataAd) { [self failLoad:error]; }
}

/// 只接受本次加载返回的原始对象，忽略上一轮的回调。
- (OSETCustomerGmNativeAdViewCreator *)creatorForOrigin:(id)origin {
    for (OSETCustomerGmNativeAdViewCreator *creator in self.nativeCreators) {
        if (creator.renderer == origin) { return creator; }
    }
    return nil;
}

- (void)registerContainerView:(UIView *)containerView andClickableViews:(NSArray<UIView *> *)views forNativeAd:(id)nativeAd {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:nativeAd];
    if (!creator || creator.invalidated) { return; }
    creator.viewController = creator.viewController ?: self.bridge.viewControllerForPresentingModalView;
    [creator registerContainer:containerView clickableViews:views];
}
- (void)unregisterClickableViewsForNativeAd:(id)nativeAd {
    [[self creatorForOrigin:nativeAd] unregisterViews];
}
- (void)setRootViewController:(UIViewController *)viewController forNativeAd:(id)nativeAd {
    [self creatorForOrigin:nativeAd].viewController = viewController;
}
- (BUMMediatedAdStatus)mediatedAdStatusWithMediatedNativeAd:(BUMMediatedNativeAd *)ad {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:ad.originMediatedNativeAd];
    BUMMediatedAdStatus status = BUMMediatedAdStatusUnknown;
    status.valid = creator && !creator.invalidated && creator.dataObject.isAdValid ? BUMMediatedAdStatusValueSure : BUMMediatedAdStatusValueDeny;
    return status;
}

- (void)OSETNativeAdRendererWillExpose:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (creator && !creator.invalidated && creator.registered) { [self.bridge nativeAd:self didVisibleWithMediatedNativeAd:renderer]; }
}
- (void)OSETNativeAdRendererDidClick:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (creator && !creator.invalidated && creator.registered) { [self.bridge nativeAd:self didClickWithMediatedNativeAd:renderer]; }
}
- (void)OSETNativeAdRendererDidClose:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (!creator || creator.invalidated || !creator.registered) { return; }
    [creator invalidate];
    [self.bridge nativeAd:self dislikeWithMediatedNativeAd:renderer closeReasons:@[]];
}
- (void)OSETNativeAdRendererDetailViewClosed:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (creator && !creator.invalidated && creator.registered) { [self.bridge nativeAd:self didDismissFullScreenModalWithMediatedNativeAd:renderer]; }
}
- (void)OSETNativeAdRendererPlayStart:(OSETNativeAdRenderer *)renderer {
    [self reportVideoState:BUPlayerStatePlaying renderer:renderer];
}
- (void)OSETNativeAdRendererPlayError:(OSETNativeAdRenderer *)renderer error:(NSError *)error {
    [self reportVideoState:BUPlayerStateFailed renderer:renderer];
}
- (void)OSETNativeAdRendererPlayComplete:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (creator && !creator.invalidated && creator.registered) {
        [self.bridge nativeAd:self videoDidPlayFinish:renderer];
    }
}
- (void)reportVideoState:(BUPlayerPlayState)state renderer:(OSETNativeAdRenderer *)renderer {
    OSETCustomerGmNativeAdViewCreator *creator = [self creatorForOrigin:renderer];
    if (creator && !creator.invalidated && creator.registered) {
        [self.bridge nativeAd:self videoStateDidChangedWithState:state andNativeAd:renderer];
    }
}

#pragma mark - Existing template path
- (BUMMediatedAdStatus)mediatedAdStatusWithExpressView:(UIView *)view { return BUMMediatedAdStatusUnknown; }
- (void)nativeExpressAdLoadSuccessWithNative:(id)native nativeExpressViews:(NSArray *)values {
    if (self.selfRendering || native != self.nativeAd || self.loadFinished) { return; }
    NSMutableArray *views = [NSMutableArray array], *exts = [NSMutableArray array];
    for (id view in ([values isKindOfClass:NSArray.class] ? values : @[])) {
        if (![view isKindOfClass:OSETBaseView.class]) { continue; }
        [views addObject:view]; [exts addObject:OSETGmLoadingExt([(OSETBaseView *)view eCPM])];
    }
    if (!views.count) { [self failLoad:[self adapterError:@"模板信息流返回空广告"]]; return; }
    self.expressViews = views.copy;
    self.renderedSizes = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
                                             valueOptions:NSPointerFunctionsStrongMemory];
    self.loadFinished = YES;
    [self.bridge nativeAd:self didLoadWithExpressViews:self.expressViews exts:exts.copy];
}
- (void)nativeExpressAdFailedToLoad:(id)ad error:(NSError *)error {
    if (!self.selfRendering && ad == self.nativeAd) { [self failLoad:error]; }
}
/// 将模板内部子视图映射回交给聚合平台 的广告视图。
- (UIView *)expressViewForCallback:(id)value {
    if (![value isKindOfClass:UIView.class]) { return nil; }
    for (UIView *view = value; view; view = view.superview) {
        if ([view isKindOfClass:OSETBaseView.class] &&
            [self.expressViews indexOfObjectIdenticalTo:(OSETBaseView *)view] != NSNotFound) { return view; }
    }
    return nil;
}

/// 两条渲染入口对相同尺寸去重，尺寸变化仍需通知聚合平台 更新布局。
- (void)nativeExpressAdRenderSuccess:(id)value {
    UIView *view = [self expressViewForCallback:value];
    if (!view) { return; }
    NSValue *size = [NSValue valueWithCGSize:view.bounds.size];
    if ([[self.renderedSizes objectForKey:view] isEqual:size]) { return; }
    [self.renderedSizes setObject:size forKey:view];
    [self.bridge nativeAd:self renderSuccessWithExpressView:view];
}
- (void)nativeExpressAdFailedToRender:(id)view {
    [self.bridge nativeAd:self renderFailWithExpressView:view andError:[self adapterError:@"信息流渲染失败"]];
}
- (void)nativeExpressAdDidClick:(id)view { [self.bridge nativeAd:self didClickWithMediatedNativeAd:view]; }
- (void)nativeExpressAdDidClose:(id)view { [self.bridge nativeAd:self didCloseWithExpressView:view closeReasons:@[]]; }
- (void)nativeExpressAdDidExposured:(id)value {
    UIView *view = [self expressViewForCallback:value];
    if (view) { [self.bridge nativeAd:self didVisibleWithMediatedNativeAd:view]; }
}
- (void)renderForExpressAdView:(UIView *)view { [self nativeExpressAdRenderSuccess:view]; }
- (void)setRootViewController:(UIViewController *)vc forExpressAdView:(UIView *)view {
    self.viewController = vc; self.nativeAd.viewController = vc;
}
- (void)didReceiveBidResult:(BUMMediaBidResult *)result {
    // 沿用 7.0.4.2 的行为。加载时提供报价，外层胜败不再转给 Core。
    (void)result;
}
- (void)dealloc {
    _nativeAd.delegate = nil; _nativeDataAd.delegate = nil;
    NSArray *creators = _nativeCreators;
    if (NSThread.isMainThread) {
        for (OSETCustomerGmNativeAdViewCreator *creator in creators) { [creator invalidate]; }
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            for (OSETCustomerGmNativeAdViewCreator *creator in creators) { [creator invalidate]; }
        });
    }
}
@end
