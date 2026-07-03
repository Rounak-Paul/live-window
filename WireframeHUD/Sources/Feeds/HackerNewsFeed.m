#import "HackerNewsFeed.h"
#import "WFHJSON.h"

static const NSUInteger kStoryCount = 5;

@implementation HackerNewsFeed

- (instancetype)init {
    return [super initWithName:@"hackernews" ttl:1800];
}

- (void)performFetch:(void (^)(NSDictionary *, NSError *))completion {
    NSURL *topURL = [NSURL URLWithString:@"https://hacker-news.firebaseio.com/v0/topstories.json"];
    [[[LiveFeed sharedSession] dataTaskWithURL:topURL
                             completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSArray *ids = data ? WFHArr([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]) : nil;
        if (!ids || ids.count == 0) {
            completion(nil, error ?: [NSError errorWithDomain:@"WFHFeed" code:1
                userInfo:@{NSLocalizedDescriptionKey: @"empty topstories"}]);
            return;
        }
        NSUInteger n = MIN(kStoryCount, ids.count);
        NSMutableArray *slots = [NSMutableArray arrayWithCapacity:n];
        for (NSUInteger i = 0; i < n; i++) [slots addObject:[NSNull null]];
        dispatch_group_t group = dispatch_group_create();
        for (NSUInteger i = 0; i < n; i++) {
            long itemID = [ids[i] longValue];
            if (itemID <= 0) continue;
            NSURL *itemURL = [NSURL URLWithString:[NSString stringWithFormat:
                @"https://hacker-news.firebaseio.com/v0/item/%ld.json", itemID]];
            dispatch_group_enter(group);
            [[[LiveFeed sharedSession] dataTaskWithURL:itemURL
                                     completionHandler:^(NSData *itemData, NSURLResponse *r2, NSError *e2) {
                NSDictionary *item = itemData ?
                    WFHDict([NSJSONSerialization JSONObjectWithData:itemData options:0 error:NULL]) : nil;
                NSString *title = WFHStr(item[@"title"]);
                if (title) {
                    double score = WFHNum(item[@"score"]);
                    slots[i] = @{
                        @"title": title,
                        @"score": isnan(score) ? @"0" : [NSString stringWithFormat:@"%.0f", score],
                    };
                }
                dispatch_group_leave(group);
            }] resume];
        }
        dispatch_group_notify(group, [LiveFeed feedQueue], ^{
            NSMutableArray *items = [NSMutableArray array];
            for (id slot in slots) {
                if (![slot isKindOfClass:[NSNull class]]) [items addObject:slot];
            }
            if (items.count == 0) {
                completion(nil, [NSError errorWithDomain:@"WFHFeed" code:2
                    userInfo:@{NSLocalizedDescriptionKey: @"no stories resolved"}]);
            } else {
                completion(@{@"items": items}, nil);
            }
        });
    }] resume];
}

- (NSDictionary *)placeholder {
    return @{@"items": @[]};
}

@end
