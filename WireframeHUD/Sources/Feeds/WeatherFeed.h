#import "LiveFeed.h"

/// wttr.in current conditions + location + astronomy. Value keys: place,
/// country, tempC, feelsC, humidity, desc, moon, sunrise, sunset, lat, lon.
@interface WeatherFeed : LiveFeed
- (instancetype)init;
@end
