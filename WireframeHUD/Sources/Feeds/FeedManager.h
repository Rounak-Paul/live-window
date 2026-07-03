#import <Foundation/Foundation.h>
#import "LiveFeed.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const WFHFeedTelemetry;
extern NSString *const WFHFeedWeather;
extern NSString *const WFHFeedISS;
extern NSString *const WFHFeedAstros;
extern NSString *const WFHFeedAPOD;
extern NSString *const WFHFeedSpaceflight;
extern NSString *const WFHFeedHackerNews;
extern NSString *const WFHFeedLobsters;
extern NSString *const WFHFeedZen;

/// Owns and starts every LiveFeed. Values are looked up by name from the
/// main thread; updates arrive via WFHFeedUpdatedNotification.
@interface FeedManager : NSObject

+ (instancetype)shared;

- (void)start;
- (void)stop;
- (void)refreshAll;

/// Latest value dictionary for the named feed (placeholder until data
/// arrives). Returns an empty dictionary for unknown names.
- (NSDictionary *)valueForFeed:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
