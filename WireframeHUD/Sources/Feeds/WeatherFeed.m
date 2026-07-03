#import "WeatherFeed.h"
#import "WFHJSON.h"

@implementation WeatherFeed

- (instancetype)init {
    return [super initWithName:@"weather" ttl:1800];
}

- (NSURLRequest *)request {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://wttr.in/?format=j1"]];
    [req setValue:@"curl/8.4" forHTTPHeaderField:@"User-Agent"];
    return req;
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    NSDictionary *root = WFHDict([NSJSONSerialization JSONObjectWithData:data options:0 error:error]);
    NSDictionary *cur = WFHDict(WFHArr(root[@"current_condition"]).firstObject);
    NSDictionary *area = WFHDict(WFHArr(root[@"nearest_area"]).firstObject);
    NSDictionary *astro = WFHDict(WFHArr(WFHDict(WFHArr(root[@"weather"]).firstObject)[@"astronomy"]).firstObject);
    if (!cur) return nil;
    return @{
        @"place": WFHStr(WFHDict(WFHArr(area[@"areaName"]).firstObject)[@"value"]) ?: @"—",
        @"country": WFHStr(WFHDict(WFHArr(area[@"country"]).firstObject)[@"value"]) ?: @"",
        @"tempC": WFHStr(cur[@"temp_C"]) ?: @"—",
        @"feelsC": WFHStr(cur[@"FeelsLikeC"]) ?: @"—",
        @"humidity": WFHStr(cur[@"humidity"]) ?: @"—",
        @"desc": WFHStr(WFHDict(WFHArr(cur[@"weatherDesc"]).firstObject)[@"value"]) ?: @"—",
        @"moon": WFHStr(astro[@"moon_phase"]) ?: @"—",
        @"sunrise": WFHStr(astro[@"sunrise"]) ?: @"—",
        @"sunset": WFHStr(astro[@"sunset"]) ?: @"—",
        @"lat": WFHStr(area[@"latitude"]) ?: @"—",
        @"lon": WFHStr(area[@"longitude"]) ?: @"—",
    };
}

- (NSDictionary *)placeholder {
    return @{@"place": @"AWAITING LINK", @"country": @"", @"tempC": @"—",
             @"feelsC": @"—", @"humidity": @"—", @"desc": @"NO DATA",
             @"moon": @"—", @"sunrise": @"—", @"sunset": @"—",
             @"lat": @"—", @"lon": @"—"};
}

@end
