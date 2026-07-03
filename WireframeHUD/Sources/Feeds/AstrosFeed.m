#import "AstrosFeed.h"
#import "WFHJSON.h"

@implementation AstrosFeed

- (instancetype)init {
    return [super initWithName:@"astros" ttl:3600];
}

- (NSURLRequest *)request {
    return [NSURLRequest requestWithURL:
        [NSURL URLWithString:@"http://api.open-notify.org/astros.json"]];
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSDictionary *root = WFHDict([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    NSArray *people = WFHArr(root[@"people"]);
    if (!people) return nil;
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    for (id p in people) {
        NSString *craft = WFHStr(WFHDict(p)[@"craft"]);
        if (!craft) continue;
        if (!counts[craft]) [order addObject:craft];
        counts[craft] = @(counts[craft].integerValue + 1);
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *craft in order) {
        [parts addObject:[NSString stringWithFormat:@"%@ %@",
                          craft.uppercaseString, counts[craft]]];
    }
    return @{
        @"count": [NSString stringWithFormat:@"%lu", (unsigned long)people.count],
        @"crafts": [parts componentsJoinedByString:@" · "],
    };
}

- (NSDictionary *)placeholder {
    return @{@"count": @"—", @"crafts": @""};
}

@end
