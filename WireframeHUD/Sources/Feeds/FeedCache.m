#import "FeedCache.h"

@implementation FeedCache {
    dispatch_queue_t _queue;
    NSMutableDictionary *_store;
    NSString *_path;
}

+ (instancetype)shared {
    static FeedCache *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[FeedCache alloc] init]; });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _queue = dispatch_queue_create("com.duke.wireframehud.feedcache", DISPATCH_QUEUE_SERIAL);
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)
                        .firstObject stringByAppendingPathComponent:@"WireframeHUD"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    _path = [dir stringByAppendingPathComponent:@"data.json"];
    _store = [NSMutableDictionary dictionary];
    NSData *data = [NSData dataWithContentsOfFile:_path];
    if (data) {
        id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            [_store addEntriesFromDictionary:parsed];
        }
    }
    return self;
}

- (NSDictionary *)entryForKey:(NSString *)key {
    __block NSDictionary *entry;
    dispatch_sync(_queue, ^{
        id e = self->_store[key];
        entry = [e isKindOfClass:[NSDictionary class]] ? e : nil;
    });
    return entry;
}

- (void)storeValue:(NSDictionary *)value forKey:(NSString *)key {
    dispatch_async(_queue, ^{
        self->_store[key] = @{
            @"updated": @([[NSDate date] timeIntervalSince1970]),
            @"value": value,
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:self->_store
                                                       options:0
                                                         error:NULL];
        if (data) [data writeToFile:self->_path atomically:YES];
    });
}

@end
