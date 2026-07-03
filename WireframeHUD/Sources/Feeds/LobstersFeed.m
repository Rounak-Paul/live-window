#import "LobstersFeed.h"
#import "WFHJSON.h"

@implementation LobstersFeed

- (instancetype)init {
    return [super initWithName:@"lobsters" ttl:1800];
}

- (NSURLRequest *)request {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://lobste.rs/hottest.json"]];
    [req setValue:@"WireframeHUD/1.0" forHTTPHeaderField:@"User-Agent"];
    return req;
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSArray *stories = WFHArr([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    if (!stories) return nil;
    NSMutableArray *items = [NSMutableArray array];
    for (id s in stories) {
        NSString *title = WFHStr(WFHDict(s)[@"title"]);
        if (!title) continue;
        double score = WFHNum(WFHDict(s)[@"score"]);
        [items addObject:@{
            @"title": title,
            @"score": isnan(score) ? @"0" : [NSString stringWithFormat:@"%.0f", score],
        }];
        if (items.count == 4) break;
    }
    if (items.count == 0) return nil;
    return @{@"items": items};
}

- (NSDictionary *)placeholder {
    return @{@"items": @[]};
}

@end
