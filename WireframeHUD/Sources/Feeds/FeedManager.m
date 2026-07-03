#import "FeedManager.h"
#import "SystemTelemetryFeed.h"
#import "WeatherFeed.h"
#import "ISSFeed.h"
#import "AstrosFeed.h"
#import "NASAFeed.h"
#import "SpaceflightNewsFeed.h"
#import "HackerNewsFeed.h"
#import "LobstersFeed.h"
#import "ZenFeed.h"

NSString *const WFHFeedTelemetry = @"telemetry";
NSString *const WFHFeedWeather = @"weather";
NSString *const WFHFeedISS = @"iss";
NSString *const WFHFeedAstros = @"astros";
NSString *const WFHFeedAPOD = @"apod";
NSString *const WFHFeedSpaceflight = @"spaceflight";
NSString *const WFHFeedHackerNews = @"hackernews";
NSString *const WFHFeedLobsters = @"lobsters";
NSString *const WFHFeedZen = @"zen";

@implementation FeedManager {
    NSDictionary<NSString *, LiveFeed *> *_feeds;
    BOOL _started;
}

+ (instancetype)shared {
    static FeedManager *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[FeedManager alloc] init]; });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    NSMutableDictionary *feeds = [NSMutableDictionary dictionary];
    for (LiveFeed *feed in @[
        [[SystemTelemetryFeed alloc] init],
        [[WeatherFeed alloc] init],
        [[ISSFeed alloc] init],
        [[AstrosFeed alloc] init],
        [[NASAFeed alloc] init],
        [[SpaceflightNewsFeed alloc] init],
        [[HackerNewsFeed alloc] init],
        [[LobstersFeed alloc] init],
        [[ZenFeed alloc] init],
    ]) {
        feeds[feed.name] = feed;
    }
    _feeds = feeds;
    return self;
}

- (void)start {
    if (_started) return;
    _started = YES;
    for (LiveFeed *feed in _feeds.allValues) [feed start];
}

- (void)stop {
    if (!_started) return;
    _started = NO;
    for (LiveFeed *feed in _feeds.allValues) [feed stop];
}

- (void)refreshAll {
    for (LiveFeed *feed in _feeds.allValues) [feed refreshNow];
}

- (NSDictionary *)valueForFeed:(NSString *)name {
    return _feeds[name].value ?: @{};
}

@end
