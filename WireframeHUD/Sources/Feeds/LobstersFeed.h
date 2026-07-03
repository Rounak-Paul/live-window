#import "LiveFeed.h"

/// Lobsters hottest stories. Value keys: items — array of {title, score}.
@interface LobstersFeed : LiveFeed
- (instancetype)init;
@end
