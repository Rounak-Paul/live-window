#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Shared JSON-file cache (~/Library/Caches/WireframeHUD/data.json) storing
/// {feedName: {updated: unixTime, value: <json>}}. Thread-safe.
@interface FeedCache : NSObject

+ (instancetype)shared;

/// Returns {@"updated": NSNumber, @"value": NSDictionary} or nil.
- (nullable NSDictionary *)entryForKey:(NSString *)key;

/// Stores `value` under `key` stamped with the current time and persists
/// asynchronously.
- (void)storeValue:(NSDictionary *)value forKey:(NSString *)key;

@end

NS_ASSUME_NONNULL_END
