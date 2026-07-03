#import "ZenFeed.h"

@implementation ZenFeed

- (instancetype)init {
    return [super initWithName:@"zen" ttl:300];
}

- (NSURLRequest *)request {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://api.github.com/zen"]];
    [req setValue:@"WireframeHUD/1.0" forHTTPHeaderField:@"User-Agent"];
    return req;
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    text = [text stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) {
        if (error) *error = [NSError errorWithDomain:@"WFHFeed" code:3
            userInfo:@{NSLocalizedDescriptionKey: @"empty zen"}];
        return nil;
    }
    return @{@"zen": text};
}

- (NSDictionary *)placeholder {
    return @{@"zen": @"It's not fully shipped until it's fast."};
}

@end
