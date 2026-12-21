// GMHealth for iOS / iPadOS: HealthKit (HKHealthStore) and CMPedometer.
//
// Rules kept here:
//  - every callback is called exactly once; answers that come after shutdown are dropped;
//  - only kinds whose option is ticked (an Info.plist key each) are ever asked for or read;
//  - no health value goes into a log, a file or an error message;
//  - nothing of HealthKit is touched where the device has no health data.
// HealthKit answers on its own queues; GMFunction::call is thread-safe and the runner delivers it on the game thread.
#import "GMHealth_ios.h"

#import <CoreMotion/CoreMotion.h>
#import <HealthKit/HealthKit.h>
#import <UIKit/UIKit.h>
#include <TargetConditionals.h>

#include <atomic>

namespace
{
// The numbers of the GML enums HealthError and HealthAccess
enum Error : int
{
    kOk = 0, kUnsupported = -1, kNotInBuild = -3, kNotAsked = -4, kRefused = -5, kInvalidArgument = -6, kCancelled = -8,
    kMissingSetup = -9, kLocked = -10, kNotFound = -12, kFailed = -99
};
enum Access : int { kAccessNotInBuild = -1, kAccessNotAsked = 0, kAccessRefused = 1, kAccessGranted = 2, kAccessUnknown = 3 };

std::atomic<int> g_generation{0};

NSString* to_ns(std::string_view s)
{
    NSString* n = [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding];
    return n ? n : @"";
}

std::string to_json(NSDictionary* d)
{
    NSData* data = [NSJSONSerialization isValidJSONObject:d] ? [NSJSONSerialization dataWithJSONObject:d options:0 error:nil] : nil;
    return data ? std::string((const char*)data.bytes, data.length) : std::string("{\"error\":-99,\"message\":\"unreadable data\"}");
}

NSDictionary* from_json(std::string_view s)
{
    id o = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:s.data() length:s.size()] options:0 error:nil];
    return [o isKindOfClass:[NSDictionary class]] ? o : @{};
}

double num(id v, double def = 0) { return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : def; }
NSString* str(id v) { return [v isKindOfClass:[NSString class]] ? v : @""; }
NSArray* arr(id v) { return [v isKindOfClass:[NSArray class]] ? v : @[]; }
NSDate* date(double unix_seconds) { return [NSDate dateWithTimeIntervalSince1970:unix_seconds]; }

// One answer. Blocks keep a copy of it.
struct Answer
{
    gm::wire::GMFunction cb;
    int generation;

    void ok(NSDictionary* data) const { send(@{ @"error": @(kOk), @"message": @"", @"data": data }); }
    void fail(int error, NSString* message) const { send(@{ @"error": @(error), @"message": message ? message : @"" }); }
    void fail(NSError* e) const
    {
        int code = kFailed;
        NSString* text = e.localizedDescription ? e.localizedDescription : @"HealthKit gave no reason";
        if ([e.domain isEqualToString:HKErrorDomain]) {
            switch (e.code) {
                case HKErrorHealthDataUnavailable: code = kUnsupported; break;
                case HKErrorHealthDataRestricted: code = kRefused; break;
                case HKErrorInvalidArgument: code = kInvalidArgument; break;
                case HKErrorAuthorizationDenied: code = kRefused; break;
                case HKErrorAuthorizationNotDetermined: code = kNotAsked; break;
                case HKErrorDatabaseInaccessible: code = kLocked; break;
                case HKErrorUserCanceled: code = kCancelled; break;
                default: break;
            }
        }
        if ([text rangeOfString:@"entitlement" options:NSCaseInsensitiveSearch].location != NSNotFound) code = kMissingSetup;
        fail(code, [NSString stringWithFormat:@"%@ (%@ %ld)", text, e.domain ? e.domain : @"", (long)e.code]);
    }

private:
    void send(NSDictionary* d) const
    {
        if (generation == g_generation.load()) cb.call(to_json(d));
    }
};

Answer answer_to(const gm::wire::GMFunction& cb) { return Answer{cb, g_generation.load()}; }

bool plist_flag(NSString* key) { return num([[NSBundle mainBundle] objectForInfoDictionaryKey:key]) != 0; }
bool plist_text(NSString* key) { return str([[NSBundle mainBundle] objectForInfoDictionaryKey:key]).length > 0; }

NSArray<NSString*>* all_kinds()
{
    return @[ @"steps", @"distance", @"floors_climbed", @"active_energy", @"workouts", @"heart_rate", @"sleep" ];
}

bool in_build(NSString* kind)
{
    static NSDictionary* keys = @{ @"steps": @"GMHealthReadSteps", @"distance": @"GMHealthReadDistance", @"floors_climbed": @"GMHealthReadFloors",
        @"active_energy": @"GMHealthReadActiveEnergy", @"workouts": @"GMHealthReadWorkouts", @"heart_rate": @"GMHealthReadHeartRate",
        @"sleep": @"GMHealthReadSleep" };
    NSString* k = keys[kind];
    return k && plist_flag(@"GMHealthStore") && plist_flag(k);
}
bool write_in_build() { return plist_flag(@"GMHealthStore") && plist_flag(@"GMHealthWriteWorkouts"); }

HKSampleType* type_of(NSString* kind)
{
    if ([kind isEqualToString:@"steps"]) return [HKQuantityType quantityTypeForIdentifier:HKQuantityTypeIdentifierStepCount];
    if ([kind isEqualToString:@"distance"]) return [HKQuantityType quantityTypeForIdentifier:HKQuantityTypeIdentifierDistanceWalkingRunning];
    if ([kind isEqualToString:@"floors_climbed"]) return [HKQuantityType quantityTypeForIdentifier:HKQuantityTypeIdentifierFlightsClimbed];
    if ([kind isEqualToString:@"active_energy"]) return [HKQuantityType quantityTypeForIdentifier:HKQuantityTypeIdentifierActiveEnergyBurned];
    if ([kind isEqualToString:@"heart_rate"]) return [HKQuantityType quantityTypeForIdentifier:HKQuantityTypeIdentifierHeartRate];
    if ([kind isEqualToString:@"sleep"]) return [HKCategoryType categoryTypeForIdentifier:HKCategoryTypeIdentifierSleepAnalysis];
    if ([kind isEqualToString:@"workouts"]) return [HKWorkoutType workoutType];
    return nil;
}

HKUnit* unit_of(NSString* kind)
{
    if ([kind isEqualToString:@"distance"]) return [HKUnit meterUnit];
    if ([kind isEqualToString:@"active_energy"]) return [HKUnit kilocalorieUnit];
    if ([kind isEqualToString:@"heart_rate"]) return [[HKUnit countUnit] unitDividedByUnit:[HKUnit minuteUnit]];
    return [HKUnit countUnit];
}

HKHealthStore* store()
{
    static HKHealthStore* s = [[HKHealthStore alloc] init];
    return s;
}

NSSet<HKSampleType*>* share_types()
{
    NSMutableSet* s = [NSMutableSet set];
    if (!write_in_build()) return s;
    [s addObject:[HKWorkoutType workoutType]];
    if (plist_flag(@"GMHealthWriteEnergy")) [s addObject:type_of(@"active_energy")];
    if (plist_flag(@"GMHealthWriteDistance")) [s addObject:type_of(@"distance")];
    return s;
}

// HealthKit stops the app when a reason text is missing. "" = fine
NSString* missing_text(bool read, bool write)
{
    if (read && !plist_text(@"NSHealthShareUsageDescription")) return @"NSHealthShareUsageDescription is missing: fill in the reason for reading in the options of the GMHealth extension";
    if (write && !plist_text(@"NSHealthUpdateUsageDescription")) return @"NSHealthUpdateUsageDescription is missing: fill in the reason for writing in the options of the GMHealth extension";
    return @"";
}

void refuse_kind(const Answer& a, NSString* kind)
{
    a.fail(kNotInBuild, [NSString stringWithFormat:@"%@: not ticked in the options of the GMHealth extension", kind]);
}

// The first check of every reading request. False: it has been answered
bool may_read(const Answer& a, NSString* kind)
{
    if (![HKHealthStore isHealthDataAvailable]) { a.fail(kUnsupported, @"this device has no health data"); return false; }
    if (!in_build(kind)) { refuse_kind(a, kind); return false; }
    NSString* t = missing_text(true, false);
    if (t.length) { a.fail(kMissingSetup, t); return false; }
    return true;
}

// The same for writing
bool may_write(const Answer& a)
{
    if (![HKHealthStore isHealthDataAvailable]) { a.fail(kUnsupported, @"this device has no health data"); return false; }
    if (!write_in_build()) { refuse_kind(a, @"writing workouts"); return false; }
    NSString* t = missing_text(false, true);
    if (t.length) { a.fail(kMissingSetup, t); return false; }
    const HKAuthorizationStatus status = [store() authorizationStatusForType:[HKWorkoutType workoutType]];
    if (status == HKAuthorizationStatusNotDetermined) { a.fail(kNotAsked, @"writing workouts: ask the player first (health_request_permission)"); return false; }
    if (status == HKAuthorizationStatusSharingDenied) { a.fail(kRefused, @"writing workouts: the player refused"); return false; }
    return true;
}

NSPredicate* time_predicate(double from, double to, bool ignore_typed)
{
    NSPredicate* p = [HKQuery predicateForSamplesWithStartDate:date(from) endDate:date(to) options:HKQueryOptionNone];
    if (!ignore_typed) return p;
    NSPredicate* typed = [HKQuery predicateForObjectsWithMetadataKey:HKMetadataKeyWasUserEntered allowedValues:@[ @YES ]];
    return [NSCompoundPredicate andPredicateWithSubpredicates:@[ p, [NSCompoundPredicate notPredicateWithSubpredicate:typed] ]];
}

// HealthWorkout <-> HKWorkoutActivityType
struct WorkoutPair { int ours; HKWorkoutActivityType theirs; };
const WorkoutPair kWorkouts[] = {
    {1, HKWorkoutActivityTypeFitnessGaming}, {2, HKWorkoutActivityTypeWalking}, {3, HKWorkoutActivityTypeRunning}, {4, HKWorkoutActivityTypeHiking},
    {5, HKWorkoutActivityTypeCycling}, {6, HKWorkoutActivityTypeSocialDance}, {6, HKWorkoutActivityTypeCardioDance},
    {7, HKWorkoutActivityTypeYoga}, {8, HKWorkoutActivityTypeTraditionalStrengthTraining}, {8, HKWorkoutActivityTypeFunctionalStrengthTraining},
    {9, HKWorkoutActivityTypeHighIntensityIntervalTraining}, {10, HKWorkoutActivityTypeStairClimbing}, {10, HKWorkoutActivityTypeStairs},
    {11, HKWorkoutActivityTypeSwimming}, {12, HKWorkoutActivityTypeRowing}, {13, HKWorkoutActivityTypeBoxing}, {13, HKWorkoutActivityTypeKickboxing},
    {14, HKWorkoutActivityTypeMartialArts}, {15, HKWorkoutActivityTypeTennis}, {16, HKWorkoutActivityTypeSoccer}, {17, HKWorkoutActivityTypeBasketball},
    {18, HKWorkoutActivityTypeClimbing}, {19, HKWorkoutActivityTypeSkatingSports}};

int workout_from(HKWorkoutActivityType t)
{
    for (const auto& w : kWorkouts) if (w.theirs == t) return w.ours;
    return 0;
}
HKWorkoutActivityType workout_to(int ours)
{
    for (const auto& w : kWorkouts) if (w.ours == ours) return w.theirs;
    return HKWorkoutActivityTypeOther;
}

// HKCategoryValueSleepAnalysis -> HealthSleep. 3, 4 and 5 (core, deep, REM) have names only from iOS 16 on.
int sleep_stage(NSInteger v)
{
    switch (v) {
        case 0: return 0;   // in bed
        case 2: return 2;   // awake
        case 3: return 3;   // core
        case 4: return 4;   // deep
        case 5: return 5;   // REM
        default: return 1;  // asleep, stage not known
    }
}

NSDictionary* sample_dict(HKSample* s, NSString* kind)
{
    NSMutableDictionary* d = [NSMutableDictionary dictionary];
    HKSource* source = s.sourceRevision.source;
    d[@"kind"] = kind;
    d[@"uid"] = s.UUID.UUIDString;
    d[@"from"] = @(s.startDate.timeIntervalSince1970);
    d[@"to"] = @(s.endDate.timeIntervalSince1970);
    d[@"typed"] = num(s.metadata[HKMetadataKeyWasUserEntered]) != 0 ? @YES : @NO;
    d[@"mine"] = [source.bundleIdentifier isEqualToString:[NSBundle mainBundle].bundleIdentifier] ? @YES : @NO;
    d[@"app"] = source.name ? source.name : @"";
    if ([s isKindOfClass:[HKQuantitySample class]]) {
        d[@"value"] = @([((HKQuantitySample*)s).quantity doubleValueForUnit:unit_of(kind)]);
    } else if ([s isKindOfClass:[HKCategorySample class]]) {
        d[@"value"] = @([s.endDate timeIntervalSinceDate:s.startDate] / 60);
        d[@"stage"] = @(sleep_stage(((HKCategorySample*)s).value));
    } else if ([s isKindOfClass:[HKWorkout class]]) {
        HKWorkout* w = (HKWorkout*)s;
        d[@"value"] = @(w.duration / 60);
        d[@"workout"] = @(workout_from(w.workoutActivityType));
        d[@"title"] = str(w.metadata[HKMetadataKeyWorkoutBrandName]);
        HKQuantity* energy = nil;
        HKQuantity* distance = nil;
        if (@available(iOS 16.0, *)) {
            energy = [w statisticsForType:(HKQuantityType*)type_of(@"active_energy")].sumQuantity;
            distance = [w statisticsForType:(HKQuantityType*)type_of(@"distance")].sumQuantity;
        } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            energy = w.totalEnergyBurned;
            distance = w.totalDistance;
#pragma clang diagnostic pop
        }
        if (energy) d[@"energy"] = @([energy doubleValueForUnit:[HKUnit kilocalorieUnit]]);
        if (distance) d[@"distance"] = @([distance doubleValueForUnit:[HKUnit meterUnit]]);
    }
    return d;
}

bool no_data(NSError* e) { return [e.domain isEqualToString:HKErrorDomain] && e.code == HKErrorNoData; }

NSString* encode_anchor(HKQueryAnchor* a)
{
    NSData* d = a ? [NSKeyedArchiver archivedDataWithRootObject:a requiringSecureCoding:YES error:nil] : nil;
    return d ? [d base64EncodedStringWithOptions:0] : @"";
}
HKQueryAnchor* decode_anchor(NSString* s)
{
    NSData* d = s.length ? [[NSData alloc] initWithBase64EncodedString:s options:0] : nil;
    return d ? [NSKeyedUnarchiver unarchivedObjectOfClass:[HKQueryAnchor class] fromData:d error:nil] : nil;
}

// HealthKit tells whether a question is left, never what the player answered about reading
void report_access(const Answer& answer, bool asked_now)
{
    const Answer a = answer;
    NSMutableDictionary* out = [NSMutableDictionary dictionary];
    dispatch_group_t group = dispatch_group_create();
    for (NSString* k in all_kinds()) {
        if (!in_build(k)) continue;
        dispatch_group_enter(group);
        [store() getRequestStatusForAuthorizationToShareTypes:[NSSet set] readTypes:[NSSet setWithObject:type_of(k)]
                                                   completion:^(HKAuthorizationRequestStatus s, NSError* e) {
            @synchronized(out) { out[k] = @(s == HKAuthorizationRequestStatusUnnecessary ? kAccessUnknown : kAccessNotAsked); }
            dispatch_group_leave(group);
        }];
    }
    dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        int w = kAccessNotInBuild;
        if (write_in_build()) {
            const HKAuthorizationStatus s = [store() authorizationStatusForType:[HKWorkoutType workoutType]];
            w = s == HKAuthorizationStatusSharingAuthorized ? kAccessGranted : (s == HKAuthorizationStatusSharingDenied ? kAccessRefused : kAccessNotAsked);
        }
        NSDictionary* read_out;
        @synchronized(out) { read_out = [out copy]; }
        a.ok(@{ @"read": read_out, @"write": @(w), @"asked_now": asked_now ? @YES : @NO });
    });
}
} // namespace

@implementation GMHealth {
    CMPedometer* _pedometer;
}

- (std::string)__health_native_info_json
{
    const bool available = [HKHealthStore isHealthDataAvailable];
    const bool used = plist_flag(@"GMHealthStore");
    NSMutableArray* kinds = [NSMutableArray array];
    for (NSString* k in all_kinds()) if (in_build(k)) [kinds addObject:k];
    NSString* reason = !used ? @"the health store is not ticked in the options of the GMHealth extension" : (available ? @"" : @"this device has no Apple Health data");
    return to_json(@{
        @"source": @"healthkit", @"status": @(available && used ? 2 : 0), @"reason": reason, @"os_version": [UIDevice currentDevice].systemVersion,
        @"simulator": TARGET_OS_SIMULATOR ? @YES : @NO, @"hides_refusals": @YES, @"history": @(-1), @"in_build": kinds,
        @"write_in_build": write_in_build() ? @YES : @NO, @"pedometer_in_build": plist_flag(@"GMHealthPedometer") ? @YES : @NO });
}

- (void)__health_native_permission:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    if (![HKHealthStore isHealthDataAvailable]) { a.fail(kUnsupported, @"this device has no health data"); return; }
    NSMutableSet<HKObjectType*>* read = [NSMutableSet set];
    for (id k in arr(q[@"kinds"])) {
        if (!in_build(str(k))) { refuse_kind(a, str(k)); return; }
        [read addObject:type_of(str(k))];
    }
    const bool write = num(q[@"write"]) != 0;
    const bool ask = num(q[@"ask"]) != 0;
    if (write && !write_in_build()) { refuse_kind(a, @"writing workouts"); return; }
    NSString* missing = missing_text(read.count > 0, write);
    if (missing.length) { a.fail(kMissingSetup, missing); return; }
    NSSet<HKSampleType*>* share = write ? share_types() : [NSSet set];
    if (!ask || (read.count == 0 && share.count == 0)) { report_access(a, false); return; }

    [store() getRequestStatusForAuthorizationToShareTypes:share readTypes:read completion:^(HKAuthorizationRequestStatus status, NSError* e) {
        if (e) { a.fail(e); return; }
        if (status == HKAuthorizationRequestStatusUnnecessary) { report_access(a, false); return; }
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                [store() requestAuthorizationToShareTypes:share readTypes:read completion:^(BOOL success, NSError* err) {
                    if (!success && err) { a.fail(err); return; }
                    report_access(a, true);
                }];
            } @catch (NSException* x) {
                a.fail(kMissingSetup, x.reason);
            }
        });
    }];
}

- (void)__health_native_totals:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    NSString* kind = str(q[@"kind"]);
    if (!may_read(a, kind)) return;
    HKSampleType* type = type_of(kind);
    if (![type isKindOfClass:[HKQuantityType class]]) { a.fail(kInvalidArgument, @"this kind has no totals"); return; }
    const double from = num(q[@"from"]);
    const double to = num(q[@"to"]);
    const int per = (int)num(q[@"per"]);
    const bool heart = [kind isEqualToString:@"heart_rate"];
    const HKStatisticsOptions options = heart ? (HKStatisticsOptionDiscreteAverage | HKStatisticsOptionDiscreteMin | HKStatisticsOptionDiscreteMax)
                                              : HKStatisticsOptionCumulativeSum;
    NSPredicate* predicate = time_predicate(from, to, num(q[@"ignore_typed"]) != 0);
    HKUnit* unit = unit_of(kind);
    NSDictionary* (^bucket)(HKStatistics*, double) = ^NSDictionary*(HKStatistics* s, double start) {
        HKQuantity* v = heart ? s.averageQuantity : s.sumQuantity;
        if (!v) return nil;
        return @{ @"from": @(start), @"value": @([v doubleValueForUnit:unit]),
                  @"lowest": @(heart && s.minimumQuantity ? [s.minimumQuantity doubleValueForUnit:unit] : 0.0),
                  @"highest": @(heart && s.maximumQuantity ? [s.maximumQuantity doubleValueForUnit:unit] : 0.0) };
    };
    if (per == 0) {
        HKStatisticsQuery* query = [[HKStatisticsQuery alloc] initWithQuantityType:(HKQuantityType*)type quantitySamplePredicate:predicate options:options
            completionHandler:^(HKStatisticsQuery* sq, HKStatistics* s, NSError* e) {
                if (e && !no_data(e)) { a.fail(e); return; }
                NSDictionary* b = s ? bucket(s, from) : nil;
                a.ok(@{ @"buckets": b ? @[ b ] : @[] });
            }];
        [store() executeQuery:query];
        return;
    }
    NSDateComponents* step = [[NSDateComponents alloc] init];
    if (per == 1) step.hour = 1; else step.day = 1;
    HKStatisticsCollectionQuery* query = [[HKStatisticsCollectionQuery alloc] initWithQuantityType:(HKQuantityType*)type quantitySamplePredicate:predicate
        options:options anchorDate:date(from) intervalComponents:step];
    query.initialResultsHandler = ^(HKStatisticsCollectionQuery* sq, HKStatisticsCollection* c, NSError* e) {
        if (e && !no_data(e)) { a.fail(e); return; }
        NSMutableArray* out = [NSMutableArray array];
        for (HKStatistics* s in c.statistics) {
            const double start = s.startDate.timeIntervalSince1970;
            if (start < from - 1 || start >= to) continue; // an entry that began before "from" opens a bucket before it
            NSDictionary* b = bucket(s, start);
            if (b) [out addObject:b];
        }
        a.ok(@{ @"buckets": out });
    };
    [store() executeQuery:query];
}

- (void)__health_native_samples:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    NSString* kind = str(q[@"kind"]);
    if (!may_read(a, kind)) return;
    const NSUInteger limit = (NSUInteger)MAX(1.0, MIN(5000.0, num(q[@"limit"], 1000)));
    NSSortDescriptor* order = [NSSortDescriptor sortDescriptorWithKey:HKSampleSortIdentifierStartDate ascending:num(q[@"newest"]) == 0];
    HKSampleQuery* query = [[HKSampleQuery alloc] initWithSampleType:type_of(kind)
        predicate:time_predicate(num(q[@"from"]), num(q[@"to"]), num(q[@"ignore_typed"]) != 0) limit:limit + 1 sortDescriptors:@[ order ]
        resultsHandler:^(HKSampleQuery* sq, NSArray<__kindof HKSample*>* results, NSError* e) {
            if (e && !no_data(e)) { a.fail(e); return; }
            NSMutableArray* out = [NSMutableArray arrayWithCapacity:results.count];
            for (HKSample* s in results) if (out.count < limit) [out addObject:sample_dict(s, kind)];
            a.ok(@{ @"samples": out, @"more": results.count > limit ? @YES : @NO });
        }];
    [store() executeQuery:query];
}

- (void)__health_native_changes:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    NSArray* kinds = arr(q[@"kinds"]);
    for (id k in kinds) if (!may_read(a, str(k))) return;
    // the token: base64 of { "from": <time>, "steps": "<base64 of the archived anchor>", ... }
    NSString* token = str(q[@"token"]);
    const bool first = token.length == 0;
    NSDictionary* old = @{};
    if (!first) {
        NSData* d = [[NSData alloc] initWithBase64EncodedString:token options:0];
        id o = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        old = [o isKindOfClass:[NSDictionary class]] ? o : @{};
        for (id k in kinds) if (!decode_anchor(str(old[k]))) { a.fail(kInvalidArgument, @"this is not a token of health_get_changes for these kinds"); return; }
    }
    // Entries are watched from 30 days before the first look on, always with the same limit. The first look walks over what is there
    // already and drops it: HealthKit's anchor only moves past entries that it has given out, so asking for nothing would leave the
    // anchor at the very beginning, and the next look would call the player's whole history new.
    const double watch_from = first ? [NSDate date].timeIntervalSince1970 - 30 * 86400.0 : num(old[@"from"]);
    NSMutableDictionary* anchors = [NSMutableDictionary dictionary];
    anchors[@"from"] = @(watch_from);
    NSMutableArray* added = [NSMutableArray array];
    NSMutableArray* removed = [NSMutableArray array];
    __block bool more = false;
    __block NSError* failure = nil;
    dispatch_group_t group = dispatch_group_create();
    const NSUInteger limit = 1000;
    for (NSString* k in kinds) {
        dispatch_group_enter(group);
        NSPredicate* p = [HKQuery predicateForSamplesWithStartDate:date(watch_from) endDate:nil options:HKQueryOptionStrictStartDate];
        HKAnchoredObjectQuery* query = [[HKAnchoredObjectQuery alloc] initWithType:type_of(k) predicate:p anchor:first ? nil : decode_anchor(str(old[k]))
            limit:first ? HKObjectQueryNoLimit : limit
            resultsHandler:^(HKAnchoredObjectQuery* sq, NSArray<__kindof HKSample*>* samples, NSArray<HKDeletedObject*>* gone, HKQueryAnchor* anchor, NSError* e) {
                @synchronized(anchors) {
                    if (e && !no_data(e)) {
                        failure = e;
                    } else {
                        anchors[k] = encode_anchor(anchor);
                        if (!first) {
                            for (HKSample* s in samples) [added addObject:sample_dict(s, k)];
                            for (HKDeletedObject* o in gone) [removed addObject:o.UUID.UUIDString];
                            if (samples.count + gone.count >= limit) more = true;
                        }
                    }
                }
                dispatch_group_leave(group);
            }];
        [store() executeQuery:query];
    }
    dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @synchronized(anchors) {
            if (failure) { a.fail(failure); return; }
            NSData* d = [NSJSONSerialization dataWithJSONObject:anchors options:0 error:nil];
            a.ok(@{ @"token": [d base64EncodedStringWithOptions:0], @"expired": @NO, @"added": added, @"removed": removed, @"more": more ? @YES : @NO });
        }
    });
}

- (void)__health_native_workout_write:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    if (!may_write(a)) return;
    NSDate* start = date(num(q[@"from"]));
    NSDate* end = date(num(q[@"to"]));
    const int ours = (int)num(q[@"workout"]);
    NSMutableArray<HKSample*>* samples = [NSMutableArray array];
    auto add = [&](NSString* kind, NSString* flag, double value) {
        HKQuantityType* t = (HKQuantityType*)type_of(kind);
        if (value <= 0 || !plist_flag(flag) || [store() authorizationStatusForType:t] != HKAuthorizationStatusSharingAuthorized) return false;
        [samples addObject:[HKQuantitySample quantitySampleWithType:t quantity:[HKQuantity quantityWithUnit:unit_of(kind) doubleValue:value] startDate:start endDate:end]];
        return true;
    };
    const bool energy = add(@"active_energy", @"GMHealthWriteEnergy", num(q[@"energy"]));
    // Apple Health keeps cycling, swimming, rowing and skating distance apart from walking and running: those are not saved
    const bool on_foot = ours != 5 && ours != 11 && ours != 12 && ours != 19;
    const bool distance = on_foot && add(@"distance", @"GMHealthWriteDistance", num(q[@"distance"]));

    HKWorkoutConfiguration* conf = [[HKWorkoutConfiguration alloc] init];
    conf.activityType = workout_to(ours);
    HKWorkoutBuilder* builder = [[HKWorkoutBuilder alloc] initWithHealthStore:store() configuration:conf device:[HKDevice localDevice]];
    NSString* title = str(q[@"title"]);

    void (^finish)(void) = ^{
        [builder endCollectionWithEndDate:end completion:^(BOOL ok, NSError* e) {
            if (!ok) { a.fail(e); return; }
            [builder finishWorkoutWithCompletion:^(HKWorkout* w, NSError* e2) {
                if (w) a.ok(@{ @"uid": w.UUID.UUIDString, @"saved_energy": energy ? @YES : @NO, @"saved_distance": distance ? @YES : @NO });
                else if (e2) a.fail(e2);
                else a.fail(kLocked, @"the phone is locked: the workout is saved, but its uid is not known");
            }];
        }];
    };
    void (^with_samples)(void) = ^{
        if (samples.count == 0) { finish(); return; }
        [builder addSamples:samples completion:^(BOOL ok, NSError* e) {
            if (ok) finish();
            else { [builder discardWorkout]; a.fail(e); }
        }];
    };
    [builder beginCollectionWithStartDate:start completion:^(BOOL ok, NSError* e) {
        if (!ok) { a.fail(e); return; }
        if (title.length == 0) { with_samples(); return; }
        [builder addMetadata:@{ HKMetadataKeyWorkoutBrandName: title } completion:^(BOOL ok2, NSError* e2) { with_samples(); }];
    }];
}

- (void)__health_native_workout_delete:(std::string_view)uid callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    if (!may_write(a)) return;
    NSUUID* u = [[NSUUID alloc] initWithUUIDString:to_ns(uid)];
    if (!u) { a.fail(kNotFound, @"no workout of this game has that uid"); return; }
    // Only this game's own entries can be found and deleted
    NSPredicate* mine = [HKQuery predicateForObjectsFromSource:[HKSource defaultSource]];
    NSPredicate* p = [NSCompoundPredicate andPredicateWithSubpredicates:@[ [HKQuery predicateForObjectWithUUID:u], mine ]];
    HKSampleQuery* query = [[HKSampleQuery alloc] initWithSampleType:[HKWorkoutType workoutType] predicate:p limit:1 sortDescriptors:nil
        resultsHandler:^(HKSampleQuery* sq, NSArray<__kindof HKSample*>* found, NSError* e) {
            if (e && !no_data(e)) { a.fail(e); return; }
            HKWorkout* w = found.firstObject;
            if (!w) { a.fail(kNotFound, @"no workout of this game has that uid"); return; }
            // its energy and distance first: they are entries of their own
            dispatch_group_t group = dispatch_group_create();
            NSPredicate* of = [NSCompoundPredicate andPredicateWithSubpredicates:@[ [HKQuery predicateForObjectsFromWorkout:w], mine ]];
            for (NSString* k in @[ @"active_energy", @"distance" ]) {
                if ([store() authorizationStatusForType:type_of(k)] != HKAuthorizationStatusSharingAuthorized) continue;
                dispatch_group_enter(group);
                [store() deleteObjectsOfType:type_of(k) predicate:of withCompletion:^(BOOL ok, NSUInteger n, NSError* e2) { dispatch_group_leave(group); }];
            }
            dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                [store() deleteObject:w withCompletion:^(BOOL ok, NSError* e3) {
                    if (ok) a.ok(@{}); else a.fail(e3);
                }];
            });
        }];
    [store() executeQuery:query];
}

- (void)__health_native_pedometer:(std::string_view)request callback:(gm::wire::GMFunction)callback
{
    const Answer a = answer_to(callback);
    NSDictionary* q = from_json(request);
    if (!plist_flag(@"GMHealthPedometer")) { refuse_kind(a, @"the phone's step counter"); return; }
    if (!plist_text(@"NSMotionUsageDescription")) { a.fail(kMissingSetup, @"NSMotionUsageDescription is missing: fill in the reason for the step counter in the options of the GMHealth extension"); return; }
    if (![CMPedometer isStepCountingAvailable]) { a.fail(kUnsupported, @"this device has no step counter"); return; }
    const CMAuthorizationStatus status = [CMPedometer authorizationStatus];
    if (status == CMAuthorizationStatusDenied || status == CMAuthorizationStatusRestricted) { a.fail(kRefused, @"step counter: the player refused"); return; }
    if (status == CMAuthorizationStatusNotDetermined && num(q[@"ask"]) == 0) { a.fail(kNotAsked, @"step counter: the player has not been asked"); return; }
    if (!_pedometer) _pedometer = [[CMPedometer alloc] init];
    const double day = num(q[@"day"]);
    [_pedometer queryPedometerDataFromDate:date(day) toDate:[NSDate date] withHandler:^(CMPedometerData* d, NSError* e) {
        if (e) {
            const bool refused = [e.domain isEqualToString:CMErrorDomain] && e.code == CMErrorMotionActivityNotAuthorized;
            a.fail(refused ? kRefused : kFailed, refused ? @"step counter: the player refused" : [NSString stringWithFormat:@"%@ (%@ %ld)", e.localizedDescription, e.domain, (long)e.code]);
            return;
        }
        a.ok(@{ @"steps": d.numberOfSteps ? d.numberOfSteps : @0, @"distance": d.distance ? d.distance : @(-1),
                @"floors_climbed": d.floorsAscended ? d.floorsAscended : @(-1), @"since": @(day), @"whole_day": @YES });
    }];
}

- (bool)__health_native_open_settings
{
    NSURL* url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    if (!url) return false;
    dispatch_async(dispatch_get_main_queue(), ^{ [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil]; });
    return true;
}

- (void)__health_native_shutdown { g_generation.fetch_add(1); }

@end
