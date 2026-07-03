#import "LiveFeed.h"

/// ISS live position via Open Notify. Value keys: lat, lon.
@interface ISSFeed : LiveFeed
- (instancetype)init;
@end
