#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main thread with the updated feed as `object` whenever a
/// feed's value changes.
extern NSNotificationName const WFHFeedUpdatedNotification;

/// Base class for all live data feeds. Provides the shared resilience
/// pattern: periodic refresh at `ttl`, disk cache warm-start, fallback to
/// last-known-good on fetch failure, and a placeholder for cold offline
/// starts. Subclasses either supply request/parseData:error: or override
/// performFetch: entirely (multi-request or local feeds).
///
/// `value` is only mutated on the main thread; observers read it there.
@interface LiveFeed : NSObject

@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSTimeInterval ttl;
@property (nonatomic, readonly) NSDictionary *value;

- (instancetype)initWithName:(NSString *)name ttl:(NSTimeInterval)ttl;

/// Loads the cached value (or placeholder) and schedules periodic fetches,
/// honoring the cache's remaining freshness for the first fetch.
- (void)start;
- (void)stop;

/// Forces an immediate fetch regardless of TTL.
- (void)refreshNow;

// Subclass customization points.

/// The single HTTP request for this feed. Default raises; override this or
/// performFetch:.
- (NSURLRequest *)request;

/// Parses a successful response body into the feed's value dictionary
/// (JSON-serializable values only). Return nil and set `error` on bad data.
- (nullable NSDictionary *)parseData:(NSData *)data error:(NSError **)error;

/// Value shown before any fetch or cache is available.
- (NSDictionary *)placeholder;

/// Whether the value is persisted to the shared disk cache (default YES;
/// local telemetry turns this off).
- (BOOL)persistsToCache;

/// Full fetch operation; runs on the shared feed queue. The default issues
/// `request` and runs parseData:error:. Completion may be called on any queue.
- (void)performFetch:(void (^)(NSDictionary *_Nullable value, NSError *_Nullable error))completion;

/// Shared URL session (20s request timeout) for subclasses that issue their
/// own requests.
+ (NSURLSession *)sharedSession;

/// Serial queue all fetch work is scheduled on.
+ (dispatch_queue_t)feedQueue;

@end

NS_ASSUME_NONNULL_END
