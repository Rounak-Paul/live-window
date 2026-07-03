#import "LiveFeed.h"
#import "FeedCache.h"

NSNotificationName const WFHFeedUpdatedNotification = @"WFHFeedUpdatedNotification";

@implementation LiveFeed {
    dispatch_source_t _timer;
}

+ (NSURLSession *)sharedSession {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20;
        cfg.timeoutIntervalForResource = 40;
        session = [NSURLSession sessionWithConfiguration:cfg];
    });
    return session;
}

+ (dispatch_queue_t)feedQueue {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.duke.wireframehud.feeds", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

- (instancetype)initWithName:(NSString *)name ttl:(NSTimeInterval)ttl {
    self = [super init];
    if (!self) return nil;
    _name = [name copy];
    _ttl = ttl;
    _value = [self placeholder];
    return self;
}

- (void)start {
    NSTimeInterval delay = 0.5 + drand48() * 2.0;
    if ([self persistsToCache]) {
        NSDictionary *entry = [[FeedCache shared] entryForKey:_name];
        NSDictionary *cached = entry[@"value"];
        if ([cached isKindOfClass:[NSDictionary class]]) {
            _value = cached;
            NSTimeInterval age = [[NSDate date] timeIntervalSince1970] -
                                 [entry[@"updated"] doubleValue];
            if (age >= 0 && age < _ttl) delay = _ttl - age;
        }
    }
    _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, [LiveFeed feedQueue]);
    dispatch_source_set_timer(_timer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                              (uint64_t)(_ttl * NSEC_PER_SEC),
                              (uint64_t)(NSEC_PER_SEC / 2));
    __weak LiveFeed *weakSelf = self;
    dispatch_source_set_event_handler(_timer, ^{ [weakSelf fetchTick]; });
    dispatch_resume(_timer);
}

- (void)stop {
    if (_timer) {
        dispatch_source_cancel(_timer);
        _timer = nil;
    }
}

- (void)refreshNow {
    dispatch_async([LiveFeed feedQueue], ^{ [self fetchTick]; });
}

- (void)fetchTick {
    [self performFetch:^(NSDictionary *value, NSError *error) {
        if (!value) {
            NSLog(@"[feed:%@] fetch failed: %@", self.name,
                  error.localizedDescription ?: @"unknown error");
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_value = value;
            if ([self persistsToCache]) {
                [[FeedCache shared] storeValue:value forKey:self.name];
            }
            [[NSNotificationCenter defaultCenter]
                postNotificationName:WFHFeedUpdatedNotification object:self];
        });
    }];
}

- (void)performFetch:(void (^)(NSDictionary *, NSError *))completion {
    NSURLRequest *req = [self request];
    [[[LiveFeed sharedSession] dataTaskWithRequest:req
                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) {
            completion(nil, error);
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if ([http isKindOfClass:[NSHTTPURLResponse class]] && http.statusCode >= 400) {
            completion(nil, [NSError errorWithDomain:@"WFHFeed"
                                                code:http.statusCode
                                            userInfo:@{NSLocalizedDescriptionKey:
                                                           [NSString stringWithFormat:@"HTTP %ld", (long)http.statusCode]}]);
            return;
        }
        NSError *parseError;
        NSDictionary *value = [self parseData:data error:&parseError];
        completion(value, parseError);
    }] resume];
}

- (NSURLRequest *)request {
    [NSException raise:NSInternalInconsistencyException
                format:@"%@ must override request or performFetch:", self.class];
    return nil;
}

- (NSDictionary *)parseData:(NSData *)data error:(NSError **)error {
    [NSException raise:NSInternalInconsistencyException
                format:@"%@ must override parseData:error:", self.class];
    return nil;
}

- (NSDictionary *)placeholder {
    return @{};
}

- (BOOL)persistsToCache {
    return YES;
}

@end
