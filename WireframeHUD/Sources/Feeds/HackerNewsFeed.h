#import "LiveFeed.h"

/// Hacker News front page (top 5 stories). Value keys: items — array of
/// {title, score}.
@interface HackerNewsFeed : LiveFeed
- (instancetype)init;
@end
