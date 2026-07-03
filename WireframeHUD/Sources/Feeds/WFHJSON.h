#ifndef WFH_JSON_H
#define WFH_JSON_H

#import <Foundation/Foundation.h>

// Type-checked accessors for untrusted JSON trees; each returns nil / NAN
// rather than throwing when the shape is unexpected.

static inline NSDictionary *_Nullable WFHDict(id _Nullable v) {
    return [v isKindOfClass:[NSDictionary class]] ? v : nil;
}

static inline NSArray *_Nullable WFHArr(id _Nullable v) {
    return [v isKindOfClass:[NSArray class]] ? v : nil;
}

static inline NSString *_Nullable WFHStr(id _Nullable v) {
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return nil;
}

static inline double WFHNum(id _Nullable v) {
    if ([v isKindOfClass:[NSNumber class]]) return [v doubleValue];
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = v;
        return s.length ? s.doubleValue : NAN;
    }
    return NAN;
}

#endif
