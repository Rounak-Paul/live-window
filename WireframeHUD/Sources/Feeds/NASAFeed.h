#import "LiveFeed.h"

/// NASA Astronomy Picture of the Day metadata. Value keys: title, date.
/// Uses DEMO_KEY (rate-limited); failures fall back to last-known-good.
@interface NASAFeed : LiveFeed
- (instancetype)init;
@end
