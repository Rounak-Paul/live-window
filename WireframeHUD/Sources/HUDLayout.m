#import "HUDLayout.h"
#import "TextBuilder.h"
#import "Feeds/FeedManager.h"
#import "Feeds/WFHJSON.h"

static const float kMargin = 56.0f;
static const float kLineH = 17.0f;
static const float kBodySize = 12.0f;
static const float kHeaderSize = 11.0f;

static NSString *wfhTruncate(NSString *s, NSUInteger max) {
    if (s.length <= max) return s;
    return [[s substringToIndex:max - 1] stringByAppendingString:@"…"];
}

static NSString *formatRate(double bps) {
    if (bps >= 1048576.0) return [NSString stringWithFormat:@"%.1f MB/S", bps / 1048576.0];
    if (bps >= 1024.0) return [NSString stringWithFormat:@"%.0f KB/S", bps / 1024.0];
    return [NSString stringWithFormat:@"%.0f B/S", bps];
}

static NSString *formatUptime(double seconds) {
    long s = (long)seconds;
    long days = s / 86400;
    long hours = (s % 86400) / 3600;
    long mins = (s % 3600) / 60;
    if (days > 0) return [NSString stringWithFormat:@"%ldD %02ld:%02ld", days, hours, mins];
    return [NSString stringWithFormat:@"%02ld:%02ld", hours, mins];
}

@implementation HUDLayout {
    GlyphAtlas *_atlas;
    TextBuilder *_builder;
    BOOL _hasTerminal;
    float _width, _height, _scale;
    CGRect _termRegion;
    NSString *_shellName;
    NSString *_gridInfo;
    NSMutableDictionary<NSString *, NSArray *> *_births;  // key -> [string, birth]
    NSTimer *_clockTimer;
    NSDateFormatter *_timeFormat;
    NSDateFormatter *_dateFormat;
}

- (instancetype)initWithAtlas:(GlyphAtlas *)atlas hasTerminal:(BOOL)hasTerminal {
    self = [super init];
    if (!self) return nil;
    _atlas = atlas;
    _builder = [[TextBuilder alloc] initWithAtlas:atlas];
    _hasTerminal = hasTerminal;
    _scale = 2.0f;
    _gridInfo = @"";
    _births = [NSMutableDictionary dictionary];
    _dirty = YES;

    _timeFormat = [[NSDateFormatter alloc] init];
    _timeFormat.dateFormat = @"HH:mm:ss";
    _dateFormat = [[NSDateFormatter alloc] init];
    _dateFormat.dateFormat = @"EEE dd MMM yyyy";

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(feedUpdated:)
                                                 name:WFHFeedUpdatedNotification
                                               object:nil];
    __weak HUDLayout *weakSelf = self;
    _clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                  repeats:YES
                                                    block:^(NSTimer *timer) {
        [weakSelf invalidate];
    }];
    return self;
}

- (void)dealloc {
    [_clockTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)feedUpdated:(NSNotification *)note {
    _dirty = YES;
}

- (void)invalidate {
    _dirty = YES;
}

- (void)setViewportWidth:(float)width
                  height:(float)height
                   scale:(float)scale
          terminalRegion:(CGRect)terminalRegion
               shellName:(NSString *)shellName
                gridInfo:(NSString *)gridInfo {
    _width = width;
    _height = height;
    _scale = scale;
    _termRegion = terminalRegion;
    _shellName = [shellName copy];
    _gridInfo = [gridInfo copy];
    _dirty = YES;
}

/// Emits one line, tracking the previous string under `key` so changed values
/// get a fresh birth stamp (flash) while stable ones keep none.
- (void)emit:(NSString *)text
         key:(NSString *)key
           x:(float)x
    baseline:(float)y
        size:(float)sizePt
        gray:(float)gray
       align:(WFHTextAlign)align
       flash:(BOOL)flash
         now:(double)now {
    float birth = 0;
    if (flash) {
        NSArray *prev = _births[key];
        if (prev && [prev[0] isEqualToString:text]) {
            birth = [prev[1] floatValue];
        } else {
            birth = (float)now;
            _births[key] = @[text, @(birth)];
        }
    }
    [_builder appendString:text
                         x:x * _scale
                  baseline:y * _scale
                fontSizePx:sizePt * _scale
                      gray:gray
                     alpha:0.92f
                     birth:birth
                     align:align];
}

- (NSData *)buildAtTime:(double)now {
    [_builder reset];
    _dirty = NO;
    if (_width < 100 || _height < 100) return _builder.vertexData;

    FeedManager *fm = [FeedManager shared];
    [self buildSystemBlock:[fm valueForFeed:WFHFeedTelemetry] now:now];
    [self buildClockBlock:[fm valueForFeed:WFHFeedZen] now:now];
    [self buildWeatherBlock:[fm valueForFeed:WFHFeedWeather] now:now];
    [self buildOrbitBlock:fm now:now];
    [self buildNewsBlocks:fm now:now];
    [self buildCornerBlock:[fm valueForFeed:WFHFeedAPOD] now:now];
    if (_hasTerminal && _shellName) [self buildTerminalLabel];
    return _builder.vertexData;
}

- (void)buildSystemBlock:(NSDictionary *)t now:(double)now {
    float x = kMargin, y = kMargin + 12;
    [self emit:[NSString stringWithFormat:@"SYS ── %@", [WFHStr(t[@"host"]) ?: @"—" uppercaseString]]
           key:@"sys.h" x:x baseline:y size:kHeaderSize gray:0.50f align:WFHTextAlignLeft flash:NO now:now];
    y += kLineH + 4;

    [self emit:[NSString stringWithFormat:@"CPU %04.1f%%  ·  LOAD %.2f %.2f %.2f",
                WFHNum(t[@"cpu"]) * 100.0, WFHNum(t[@"load1"]), WFHNum(t[@"load5"]), WFHNum(t[@"load15"])]
           key:@"sys.cpu" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"MEM %05.1f / %.0f GB", WFHNum(t[@"memUsedGB"]), WFHNum(t[@"memTotalGB"])]
           key:@"sys.mem" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"DSK %.0f GB FREE / %.0f GB", WFHNum(t[@"diskFreeGB"]), WFHNum(t[@"diskTotalGB"])]
           key:@"sys.dsk" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"NET ↓ %@   ↑ %@", formatRate(WFHNum(t[@"rxBps"])), formatRate(WFHNum(t[@"txBps"]))]
           key:@"sys.net" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    double battery = WFHNum(t[@"battery"]);
    NSString *power = battery >= 0
        ? [NSString stringWithFormat:@"PWR %.0f%%%@", battery, WFHNum(t[@"charging"]) > 0 ? @" CHARGING" : @""]
        : @"PWR AC";
    [self emit:[NSString stringWithFormat:@"%@  ·  THERM %@", power, WFHStr(t[@"thermal"]) ?: @"—"]
           key:@"sys.pwr" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"UP %@  ·  FG %@", formatUptime(WFHNum(t[@"uptime"])),
                [wfhTruncate(WFHStr(t[@"front"]) ?: @"—", 20) uppercaseString]]
           key:@"sys.up" x:x baseline:y size:kBodySize gray:0.70f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    NSArray *procs = WFHArr(t[@"procs"]);
    NSMutableArray *parts = [NSMutableArray array];
    for (id p in procs) {
        NSString *name = WFHStr(WFHDict(p)[@"name"]);
        if (!name) continue;
        [parts addObject:[NSString stringWithFormat:@"%@ %.0f", wfhTruncate(name, 14), WFHNum(WFHDict(p)[@"cpu"])]];
    }
    if (parts.count) {
        [self emit:[NSString stringWithFormat:@"HOT %@", [parts componentsJoinedByString:@" · "]]
               key:@"sys.proc" x:x baseline:y size:kHeaderSize gray:0.55f align:WFHTextAlignLeft flash:YES now:now];
    }
}

- (void)buildClockBlock:(NSDictionary *)zen now:(double)now {
    float cx = _width * 0.5f;
    NSDate *date = [NSDate date];
    [self emit:[_timeFormat stringFromDate:date]
           key:@"clk.t" x:cx baseline:kMargin + 34 size:38 gray:0.95f align:WFHTextAlignCenter flash:NO now:now];
    [self emit:[[_dateFormat stringFromDate:date] uppercaseString]
           key:@"clk.d" x:cx baseline:kMargin + 54 size:kBodySize gray:0.55f align:WFHTextAlignCenter flash:NO now:now];
    NSString *zenLine = WFHStr(zen[@"zen"]);
    if (zenLine.length) {
        [self emit:wfhTruncate(zenLine, 64)
               key:@"clk.z" x:cx baseline:kMargin + 74 size:kHeaderSize gray:0.40f align:WFHTextAlignCenter flash:YES now:now];
    }
}

- (void)buildWeatherBlock:(NSDictionary *)w now:(double)now {
    float x = _width - kMargin, y = kMargin + 12;
    NSString *place = [NSString stringWithFormat:@"ATMOS ── %@ %@",
                       [WFHStr(w[@"place"]) ?: @"—" uppercaseString],
                       [WFHStr(w[@"country"]) ?: @"" uppercaseString]];
    [self emit:place key:@"wx.h" x:x baseline:y size:kHeaderSize gray:0.50f align:WFHTextAlignRight flash:NO now:now];
    y += kLineH + 4;

    [self emit:[NSString stringWithFormat:@"%@°C  FEELS %@°C  ·  RH %@%%",
                WFHStr(w[@"tempC"]) ?: @"—", WFHStr(w[@"feelsC"]) ?: @"—", WFHStr(w[@"humidity"]) ?: @"—"]
           key:@"wx.t" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignRight flash:YES now:now];
    y += kLineH;

    [self emit:[wfhTruncate(WFHStr(w[@"desc"]) ?: @"—", 36) uppercaseString]
           key:@"wx.d" x:x baseline:y size:kBodySize gray:0.70f align:WFHTextAlignRight flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"MOON %@", [WFHStr(w[@"moon"]) ?: @"—" uppercaseString]]
           key:@"wx.m" x:x baseline:y size:kBodySize gray:0.70f align:WFHTextAlignRight flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"RISE %@  ·  SET %@", WFHStr(w[@"sunrise"]) ?: @"—", WFHStr(w[@"sunset"]) ?: @"—"]
           key:@"wx.s" x:x baseline:y size:kBodySize gray:0.70f align:WFHTextAlignRight flash:YES now:now];
    y += kLineH;

    [self emit:[NSString stringWithFormat:@"%@ %@", WFHStr(w[@"lat"]) ?: @"—", WFHStr(w[@"lon"]) ?: @"—"]
           key:@"wx.c" x:x baseline:y size:kHeaderSize gray:0.45f align:WFHTextAlignRight flash:NO now:now];
}

- (void)buildOrbitBlock:(FeedManager *)fm now:(double)now {
    NSDictionary *iss = [fm valueForFeed:WFHFeedISS];
    NSDictionary *astros = [fm valueForFeed:WFHFeedAstros];
    float x = kMargin, y = kMargin + 12 + 8 * kLineH + 44;

    [self emit:@"ORBIT ── ISS" key:@"orb.h" x:x baseline:y size:kHeaderSize gray:0.50f align:WFHTextAlignLeft flash:NO now:now];
    y += kLineH + 4;

    [self emit:[NSString stringWithFormat:@"LAT %@   LON %@", WFHStr(iss[@"lat"]) ?: @"—", WFHStr(iss[@"lon"]) ?: @"—"]
           key:@"orb.pos" x:x baseline:y size:kBodySize gray:0.85f align:WFHTextAlignLeft flash:YES now:now];
    y += kLineH;

    NSString *crafts = WFHStr(astros[@"crafts"]) ?: @"";
    [self emit:[NSString stringWithFormat:@"CREW %@ IN SPACE%@%@",
                WFHStr(astros[@"count"]) ?: @"—",
                crafts.length ? @"  ·  " : @"", crafts]
           key:@"orb.crew" x:x baseline:y size:kBodySize gray:0.70f align:WFHTextAlignLeft flash:YES now:now];
}

- (void)buildNewsBlocks:(FeedManager *)fm now:(double)now {
    float x = _width - kMargin;
    float y = kMargin + 12 + 6 * kLineH + 44;

    y = [self emitList:WFHArr([fm valueForFeed:WFHFeedHackerNews][@"items"])
                header:@"WIRE ── HACKER NEWS"
             keyPrefix:@"hn"
                     x:x y:y
             formatter:^NSString *(NSDictionary *item) {
        return [NSString stringWithFormat:@"%@ ▲  %@", WFHStr(item[@"score"]) ?: @"0",
                wfhTruncate(WFHStr(item[@"title"]) ?: @"", 52)];
    } now:now];

    y = [self emitList:WFHArr([fm valueForFeed:WFHFeedLobsters][@"items"])
                header:@"LOBSTERS"
             keyPrefix:@"lob"
                     x:x y:y
             formatter:^NSString *(NSDictionary *item) {
        return [NSString stringWithFormat:@"%@ ▲  %@", WFHStr(item[@"score"]) ?: @"0",
                wfhTruncate(WFHStr(item[@"title"]) ?: @"", 52)];
    } now:now];

    [self emitList:WFHArr([fm valueForFeed:WFHFeedSpaceflight][@"items"])
            header:@"SPACEFLIGHT"
         keyPrefix:@"sfn"
                 x:x y:y
         formatter:^NSString *(NSDictionary *item) {
        NSString *site = WFHStr(item[@"site"]) ?: @"";
        return [NSString stringWithFormat:@"%@%@%@", wfhTruncate(WFHStr(item[@"title"]) ?: @"", 46),
                site.length ? @" — " : @"", [site uppercaseString]];
    } now:now];
}

/// Emits a right-aligned headline list; returns the next block's start y.
- (float)emitList:(NSArray *)items
           header:(NSString *)header
        keyPrefix:(NSString *)prefix
                x:(float)x
                y:(float)y
        formatter:(NSString *(^)(NSDictionary *))formatter
              now:(double)now {
    [self emit:header key:[prefix stringByAppendingString:@".h"]
             x:x baseline:y size:kHeaderSize gray:0.50f align:WFHTextAlignRight flash:NO now:now];
    y += kLineH + 2;
    NSUInteger i = 0;
    for (id item in items) {
        NSDictionary *d = WFHDict(item);
        if (!d) continue;
        [self emit:formatter(d)
               key:[NSString stringWithFormat:@"%@.%lu", prefix, (unsigned long)i]
                 x:x baseline:y size:kHeaderSize gray:0.72f align:WFHTextAlignRight flash:YES now:now];
        y += kLineH - 2;
        i++;
    }
    if (i == 0) {
        [self emit:@"NO LINK" key:[prefix stringByAppendingString:@".n"]
                 x:x baseline:y size:kHeaderSize gray:0.35f align:WFHTextAlignRight flash:NO now:now];
        y += kLineH - 2;
    }
    return y + 20;
}

- (void)buildCornerBlock:(NSDictionary *)apod now:(double)now {
    float x = _width - kMargin;
    NSString *title = WFHStr(apod[@"title"]);
    if (title.length) {
        [self emit:[NSString stringWithFormat:@"APOD ── %@", wfhTruncate(title, 48)]
               key:@"apod" x:x baseline:_height - kMargin - 16 size:kHeaderSize gray:0.50f
             align:WFHTextAlignRight flash:YES now:now];
    }
    [self emit:_gridInfo key:@"grid" x:x baseline:_height - kMargin size:10 gray:0.30f
         align:WFHTextAlignRight flash:NO now:now];
}

- (void)buildTerminalLabel {
    double now = 0;  // static label, never flashes
    [self emit:[NSString stringWithFormat:@"SHELL ── %@", [_shellName uppercaseString]]
           key:@"term.h"
             x:(float)_termRegion.origin.x
      baseline:(float)_termRegion.origin.y - 14
          size:kHeaderSize gray:0.55f align:WFHTextAlignLeft flash:NO now:now];
}

@end
