#import "LiveFeed.h"

/// Humans currently in space via Open Notify. Value keys: count, crafts
/// (e.g. "ISS 7 · TIANGONG 3").
@interface AstrosFeed : LiveFeed
- (instancetype)init;
@end
