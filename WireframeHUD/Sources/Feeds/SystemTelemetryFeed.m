#import "SystemTelemetryFeed.h"
#import <Cocoa/Cocoa.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/sysctl.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <net/if.h>
#include <net/if_var.h>
#include <ifaddrs.h>
#include <libproc.h>
#include <unistd.h>

static const double kGiB = 1073741824.0;

@implementation SystemTelemetryFeed {
    host_cpu_load_info_data_t _prevTicks;
    BOOL _hasPrevTicks;
    uint64_t _prevRx, _prevTx;
    double _prevNetTime;
    NSMutableDictionary<NSNumber *, NSNumber *> *_prevProcTime;
    double _prevProcSample;
    double _machTicksToSeconds;
}

- (instancetype)init {
    self = [super initWithName:@"telemetry" ttl:5];
    if (!self) return nil;
    _prevProcTime = [NSMutableDictionary dictionary];
    mach_timebase_info_data_t tb;
    mach_timebase_info(&tb);
    _machTicksToSeconds = (double)tb.numer / (double)tb.denom / 1e9;
    return self;
}

- (BOOL)persistsToCache {
    return NO;
}

- (void)performFetch:(void (^)(NSDictionary *, NSError *))completion {
    NSMutableDictionary *v = [NSMutableDictionary dictionary];
    [self sampleCPU:v];
    [self sampleMemory:v];
    [self sampleDisk:v];
    [self sampleBattery:v];
    [self sampleNetwork:v];
    [self sampleProcesses:v];
    [self sampleMisc:v];
    completion(v, nil);
}

- (void)sampleCPU:(NSMutableDictionary *)v {
    double loads[3] = {0, 0, 0};
    getloadavg(loads, 3);
    v[@"load1"] = @(loads[0]);
    v[@"load5"] = @(loads[1]);
    v[@"load15"] = @(loads[2]);

    host_cpu_load_info_data_t ticks;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO,
                        (host_info_t)&ticks, &count) == KERN_SUCCESS) {
        double usage = 0;
        if (_hasPrevTicks) {
            uint64_t busy = 0, total = 0;
            for (int i = 0; i < CPU_STATE_MAX; i++) {
                uint64_t d = ticks.cpu_ticks[i] - _prevTicks.cpu_ticks[i];
                total += d;
                if (i != CPU_STATE_IDLE) busy += d;
            }
            if (total > 0) usage = (double)busy / (double)total;
        }
        _prevTicks = ticks;
        _hasPrevTicks = YES;
        v[@"cpu"] = @(usage);
    } else {
        v[@"cpu"] = @(0);
    }
}

- (void)sampleMemory:(NSMutableDictionary *)v {
    uint64_t memsize = 0;
    size_t len = sizeof(memsize);
    sysctlbyname("hw.memsize", &memsize, &len, NULL, 0);

    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    vm_size_t page = 0;
    host_page_size(mach_host_self(), &page);
    double used = 0;
    if (host_statistics64(mach_host_self(), HOST_VM_INFO64,
                          (host_info64_t)&vm, &count) == KERN_SUCCESS) {
        used = (double)(vm.active_count + vm.wire_count +
                        vm.compressor_page_count) * (double)page;
    }
    v[@"memUsedGB"] = @(used / kGiB);
    v[@"memTotalGB"] = @((double)memsize / kGiB);
}

- (void)sampleDisk:(NSMutableDictionary *)v {
    struct statfs fs;
    if (statfs("/", &fs) == 0) {
        double bsize = (double)fs.f_bsize;
        v[@"diskFreeGB"] = @((double)fs.f_bavail * bsize / kGiB);
        v[@"diskTotalGB"] = @((double)fs.f_blocks * bsize / kGiB);
    } else {
        v[@"diskFreeGB"] = @(0);
        v[@"diskTotalGB"] = @(0);
    }
}

- (void)sampleBattery:(NSMutableDictionary *)v {
    v[@"battery"] = @(-1);
    v[@"charging"] = @(0);
    CFTypeRef blob = IOPSCopyPowerSourcesInfo();
    if (!blob) return;
    CFArrayRef sources = IOPSCopyPowerSourcesList(blob);
    if (sources) {
        for (CFIndex i = 0; i < CFArrayGetCount(sources); i++) {
            CFDictionaryRef desc = IOPSGetPowerSourceDescription(
                blob, CFArrayGetValueAtIndex(sources, i));
            if (!desc) continue;
            NSDictionary *d = (__bridge NSDictionary *)desc;
            NSNumber *cap = d[@(kIOPSCurrentCapacityKey)];
            if ([cap isKindOfClass:[NSNumber class]]) {
                v[@"battery"] = cap;
                v[@"charging"] = @([d[@(kIOPSIsChargingKey)] boolValue] ? 1 : 0);
                break;
            }
        }
        CFRelease(sources);
    }
    CFRelease(blob);
}

- (void)sampleNetwork:(NSMutableDictionary *)v {
    uint64_t rx = 0, tx = 0;
    struct ifaddrs *addrs = NULL;
    if (getifaddrs(&addrs) == 0) {
        for (struct ifaddrs *a = addrs; a; a = a->ifa_next) {
            if (!a->ifa_addr || a->ifa_addr->sa_family != AF_LINK) continue;
            if (strncmp(a->ifa_name, "en", 2) != 0) continue;
            struct if_data *data = (struct if_data *)a->ifa_data;
            if (!data) continue;
            rx += data->ifi_ibytes;
            tx += data->ifi_obytes;
        }
        freeifaddrs(addrs);
    }
    double now = [[NSDate date] timeIntervalSince1970];
    double rxBps = 0, txBps = 0;
    if (_prevNetTime > 0 && now > _prevNetTime && rx >= _prevRx && tx >= _prevTx) {
        double dt = now - _prevNetTime;
        rxBps = (double)(rx - _prevRx) / dt;
        txBps = (double)(tx - _prevTx) / dt;
    }
    _prevRx = rx;
    _prevTx = tx;
    _prevNetTime = now;
    v[@"rxBps"] = @(rxBps);
    v[@"txBps"] = @(txBps);
}

- (void)sampleProcesses:(NSMutableDictionary *)v {
    int size = proc_listallpids(NULL, 0);
    if (size <= 0) {
        v[@"procs"] = @[];
        return;
    }
    int capacity = size + 64;
    pid_t *pids = malloc(capacity * sizeof(pid_t));
    int count = proc_listallpids(pids, capacity * (int)sizeof(pid_t));
    double now = [[NSDate date] timeIntervalSince1970];
    double wall = now - _prevProcSample;
    NSMutableDictionary<NSNumber *, NSNumber *> *current = [NSMutableDictionary dictionary];
    NSMutableArray<NSDictionary *> *top = [NSMutableArray array];

    for (int i = 0; i < count; i++) {
        pid_t pid = pids[i];
        if (pid <= 0) continue;
        struct proc_taskinfo pti;
        if (proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &pti, sizeof(pti)) != sizeof(pti)) {
            continue;
        }
        // pti times are in mach ticks; convert via timebase (verified on arm64).
        double seconds = (double)(pti.pti_total_user + pti.pti_total_system) *
                         _machTicksToSeconds;
        NSNumber *key = @(pid);
        current[key] = @(seconds);
        NSNumber *prev = _prevProcTime[key];
        if (prev && wall > 0.5) {
            double pct = (seconds - prev.doubleValue) / wall * 100.0;
            if (pct > 0.5) {
                char name[2 * MAXCOMLEN + 1] = {0};
                proc_name(pid, name, sizeof(name));
                if (name[0]) {
                    [top addObject:@{@"name": @(name), @"cpu": @(pct)}];
                }
            }
        }
    }
    free(pids);
    _prevProcTime = current;
    _prevProcSample = now;

    [top sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"cpu"] compare:a[@"cpu"]];
    }];
    v[@"procs"] = top.count > 3 ? [top subarrayWithRange:NSMakeRange(0, 3)] : top;
}

- (void)sampleMisc:(NSMutableDictionary *)v {
    struct timeval boot;
    size_t len = sizeof(boot);
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &boot, &len, NULL, 0) == 0) {
        v[@"uptime"] = @([[NSDate date] timeIntervalSince1970] - (double)boot.tv_sec);
    } else {
        v[@"uptime"] = @(0);
    }

    char host[256] = {0};
    gethostname(host, sizeof(host) - 1);
    NSString *hostname = @(host);
    if ([hostname hasSuffix:@".local"]) {
        hostname = [hostname substringToIndex:hostname.length - 6];
    }
    v[@"host"] = hostname;

    switch (NSProcessInfo.processInfo.thermalState) {
        case NSProcessInfoThermalStateNominal:  v[@"thermal"] = @"NOMINAL"; break;
        case NSProcessInfoThermalStateFair:     v[@"thermal"] = @"FAIR"; break;
        case NSProcessInfoThermalStateSerious:  v[@"thermal"] = @"SERIOUS"; break;
        case NSProcessInfoThermalStateCritical: v[@"thermal"] = @"CRITICAL"; break;
    }

    __block NSString *front = @"—";
    dispatch_sync(dispatch_get_main_queue(), ^{
        NSString *name = NSWorkspace.sharedWorkspace.frontmostApplication.localizedName;
        if (name.length) front = name;
    });
    v[@"front"] = front;
}

- (NSDictionary *)placeholder {
    return @{@"cpu": @(0), @"load1": @(0), @"load5": @(0), @"load15": @(0),
             @"memUsedGB": @(0), @"memTotalGB": @(0),
             @"diskFreeGB": @(0), @"diskTotalGB": @(0),
             @"rxBps": @(0), @"txBps": @(0),
             @"battery": @(-1), @"charging": @(0),
             @"thermal": @"—", @"front": @"—", @"uptime": @(0),
             @"host": @"—", @"procs": @[]};
}

@end
