#import "NASAFeed.h"
#import "WFHJSON.h"

@implementation NASAFeed

- (instancetype)init {
    return [super initWithName:@"apod" ttl:1800];
}

- (NSURLRequest *)request {
    return [NSURLRequest requestWithURL:[NSURL URLWithString:
        @"https://api.nasa.gov/planetary/apod?api_key=DEMO_KEY&thumbs=true"]];
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSDictionary *root = WFHDict([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    NSString *title = WFHStr(root[@"title"]);
    if (!title) return nil;
    return @{
        @"title": title,
        @"date": WFHStr(root[@"date"]) ?: @"",
    };
}

- (NSDictionary *)placeholder {
    return @{@"title": @"NO DOWNLINK", @"date": @""};
}

@end
