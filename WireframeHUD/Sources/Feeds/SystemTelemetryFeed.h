#import "LiveFeed.h"

/// Local machine telemetry sampled every 5s through native APIs only
/// (host_statistics, sysctl, statfs, IOKit power sources, getifaddrs,
/// libproc). Value keys:
///   cpu (0..1), load1/load5/load15, memUsedGB, memTotalGB, diskFreeGB,
///   diskTotalGB, rxBps, txBps, battery (-1 if none), charging (0/1),
///   thermal, front, uptime (s), host, procs — array of {name, cpu}.
/// Never persisted to the disk cache.
@interface SystemTelemetryFeed : LiveFeed
- (instancetype)init;
@end
