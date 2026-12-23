#import <BUAdSDK/BUAdSDK.h>
#import <OSETSDK/OSETSDK.h>

NS_ASSUME_NONNULL_BEGIN

/// Converts public OSET native assets to the mediation platform’s material format.
@interface OSETCustomerGmNativeAdData : NSObject <BUMMediatedNativeAdData>
- (instancetype)initWithDataObject:(OSETNativeDataAdObject *)dataObject;
@end

NS_ASSUME_NONNULL_END
