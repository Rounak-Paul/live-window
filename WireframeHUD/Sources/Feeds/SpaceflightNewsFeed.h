#import "LiveFeed.h"

/// Spaceflight News API v4 headlines. Value keys: items — array of
/// {title, site}.
@interface SpaceflightNewsFeed : LiveFeed
- (instancetype)init;
@end
