#import "OSETCustomerGmNativeAdViewCreator.h"
#import <OSETSDK/OSETMediaView.h>

@interface OSETGmNativeMediaContainer : UIView
@property (nonatomic, strong) UIView *contentView;
@end
@implementation OSETGmNativeMediaContainer
- (void)setContentView:(UIView *)view {
    if (_contentView == view) { return; }
    [_contentView removeFromSuperview];
    _contentView = view;
    if (view) { [self addSubview:view]; [self setNeedsLayout]; }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.frame = self.bounds;
}
@end

@interface OSETCustomerGmNativeAdViewCreator ()
@property (nonatomic, weak) OSETNativeAdRenderer *legacyRenderer;
@property (nonatomic, strong) OSETNativeDataAdObject *dataObject;
@property (nonatomic, strong) OSETNativeDataAd *loadedAd;
@property (nonatomic, strong) OSETNativeAdRenderer *renderer;
@property (nonatomic, assign, getter=isInvalidated) BOOL invalidated;
@property (nonatomic, strong) OSETGmNativeMediaContainer *mediaContainer;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, assign) NSUInteger registrationGeneration;
@property (nonatomic, assign) BOOL registered;
@property (nonatomic, weak) UIView *registeredContainer;
@property (nonatomic, copy) NSArray<UIView *> *registeredClickTargets;
@end

@implementation OSETCustomerGmNativeAdViewCreator

/// 外部旧调用方只借用媒体视图，不接管渲染器的代理或解绑操作。
- (instancetype)initWithRenderer:(OSETNativeAdRenderer *)renderer {
    if ((self = [super init])) { _legacyRenderer = renderer; }
    return self;
}

- (instancetype)initWithDataObject:(OSETNativeDataAdObject *)dataObject
                         loadedAd:(OSETNativeDataAd *)loadedAd
                         renderer:(OSETNativeAdRenderer *)renderer {
    if ((self = [super init])) {
        _dataObject = dataObject;
        _loadedAd = loadedAd;
        _renderer = renderer;
        _renderer.dataObject = dataObject;
    }
    return self;
}

- (void)setViewController:(UIViewController *)viewController {
    _viewController = viewController;
    self.loadedAd.viewController = viewController;
    self.renderer.viewController = viewController;
}

/// 优先用首个有效点击视图判断曝光，其余点击区域仍按原容器过滤。
- (BOOL)registerContainer:(UIView *)container clickableViews:(NSArray<UIView *> *)views {
    if (self.invalidated || ![container isKindOfClass:UIView.class] || !self.dataObject.isAdValid) { return NO; }
    NSMutableArray<UIView *> *validViews = [NSMutableArray array];
    for (id view in ([views isKindOfClass:NSArray.class] ? views : @[])) {
        if ([view isKindOfClass:UIView.class] && (view == container || [view isDescendantOfView:container])) {
            [validViews addObject:view];
        }
    }
    UIView *exposureView = validViews.firstObject ?: container;
    NSUInteger generation = ++self.registrationGeneration;
    BOOL sameContainer = self.registered && self.registeredContainer == exposureView && self.renderer.dataObject == self.dataObject;
    // Core 自有素材的手势随容器注册。仅次要点击区域改变时也须解绑旧手势。
    // 第三方素材仍交给 Core 的平台绑定逻辑，避免销毁只允许注册一次的素材。
    if (self.dataObject.isSS) {
        sameContainer = sameContainer && self.registeredClickTargets.count == validViews.count;
        for (NSUInteger i = 0; sameContainer && i < validViews.count; ++i) {
            sameContainer = self.registeredClickTargets[i] == validViews[i];
        }
        self.registeredClickTargets = validViews;
    }
    if (!sameContainer) {
        self.renderer.dataObject = self.dataObject;
        self.registered = YES;
        self.registeredContainer = exposureView;
        [self.renderer registerContainerView:exposureView withDataObject:self.dataObject];
    }
    // Registration can synchronously expose/close the ad and reenter the bridge.
    if (self.invalidated || generation != self.registrationGeneration) { return NO; }
    [self.renderer registerClickableViews:validViews];
    if (self.invalidated || generation != self.registrationGeneration) { return NO; }
    if ([self.closeButton isDescendantOfView:container]) {
        [self.renderer registerCloseView:self.closeButton];
    }
    if (self.invalidated || generation != self.registrationGeneration) { return NO; }
    [self refreshMediaView];
    return YES;
}

- (void)refreshMediaView {
    if (self.invalidated || !self.dataObject.isVideoAd) { return; }
    if (!self.mediaContainer) { self.mediaContainer = [OSETGmNativeMediaContainer new]; }
    self.mediaContainer.contentView = self.renderer.mediaView;
    if ([self.mediaContainer.contentView isKindOfClass:OSETMediaView.class]) {
        [(OSETMediaView *)self.mediaContainer.contentView muteEnable:self.loadedAd.videoMuted];
    }
}

- (void)unregisterViews {
    if (!self.registered) { return; }
    ++self.registrationGeneration;
    self.registered = NO;
    self.registeredContainer = nil;
    self.registeredClickTargets = nil;
    // 空点击数组时 Core 可能跳过关闭按钮清理，仅移除渲染器自己的事件。
    [self.closeButton removeTarget:self.renderer action:NULL forControlEvents:UIControlEventTouchUpInside];
    [self.renderer unregisterDataObject];
    self.mediaContainer.contentView = nil;
}

- (void)invalidate {
    if (self.invalidated) { return; }
    self.invalidated = YES;
    self.renderer.delegate = nil;
    [self unregisterViews];
}

- (UIView *)mediaView {
    OSETNativeAdRenderer *legacy = self.legacyRenderer;
    if (legacy) { return legacy.dataObject.isVideoAd ? legacy.mediaView : nil; }
    if (self.invalidated || !self.dataObject.isVideoAd) { return nil; }
    [self refreshMediaView];
    return self.mediaContainer;
}
- (UIButton *)dislikeBtn {
    if (!self.closeButton) {
        self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [self.closeButton setTitle:@"×" forState:UIControlStateNormal];
        self.closeButton.accessibilityLabel = @"关闭广告";
    }
    return self.closeButton;
}
- (BOOL)hasSupportActionBtn { return YES; }
- (UILabel *)titleLabel { return nil; }
- (UILabel *)descLabel { return nil; }
- (UIImageView *)iconImageView { return nil; }
- (UIImageView *)imageView { return nil; }
- (UIButton *)callToActionBtn { return nil; }
- (UIView *)advertiserView { return nil; }
- (UIView *)ecMallView { return nil; }
- (UIView *)adLogoView { return nil; }

- (void)dealloc {
    if (!_renderer || _invalidated) { return; }
    OSETNativeAdRenderer *renderer = _renderer;
    if (NSThread.isMainThread) {
        renderer.delegate = nil;
        [renderer unregisterDataObject];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            renderer.delegate = nil;
            [renderer unregisterDataObject];
        });
    }
}

@end
