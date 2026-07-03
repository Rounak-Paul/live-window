#import "SpaceflightNewsFeed.h"
#import "WFHJSON.h"

@implementation SpaceflightNewsFeed

- (instancetype)init {
    return [super initWithName:@"spaceflight" ttl:1800];
}

- (NSURLRequest *)request {
    return [NSURLRequest requestWithURL:[NSURL URLWithString:
        @"https://api.spaceflightnewsapi.net/v4/articles/?limit=4"]];
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSDictionary *root = WFHDict([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    NSArray *results = WFHArr(root[@"results"]);
    if (!results) return nil;
    NSMutableArray *items = [NSMutableArray array];
    for (id r in results) {
        NSString *title = WFHStr(WFHDict(r)[@"title"]);
        if (!title) continue;
        [items addObject:@{
            @"title": title,
            @"site": WFHStr(WFHDict(r)[@"news_site"]) ?: @"",
        }];
    }
    if (items.count == 0) return nil;
    return @{@"items": items};
}

- (NSDictionary *)placeholder {
    return @{@"items": @[]};
}

@end
