#import "ISSFeed.h"
#import "WFHJSON.h"

@implementation ISSFeed

- (instancetype)init {
    return [super initWithName:@"iss" ttl:60];
}

- (NSURLRequest *)request {
    return [NSURLRequest requestWithURL:
        [NSURL URLWithString:@"http://api.open-notify.org/iss-now.json"]];
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSDictionary *root = WFHDict([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    NSDictionary *pos = WFHDict(root[@"iss_position"]);
    double lat = WFHNum(pos[@"latitude"]);
    double lon = WFHNum(pos[@"longitude"]);
    if (isnan(lat) || isnan(lon)) return nil;
    return @{
        @"lat": [NSString stringWithFormat:@"%+08.4f", lat],
        @"lon": [NSString stringWithFormat:@"%+09.4f", lon],
    };
}

- (NSDictionary *)placeholder {
    return @{@"lat": @"—", @"lon": @"—"};
}

@end
