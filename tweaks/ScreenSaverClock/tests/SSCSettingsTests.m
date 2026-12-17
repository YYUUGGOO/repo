// Foundation-only unit tests for SSCSettings. Build and run with tests/run_tests.sh.
#import <Foundation/Foundation.h>
#import "../Shared/SSCSettings.h"

static int gFailures = 0;
static int gPasses = 0;

#define CHECK(cond, ...) do { \
    if (cond) { gPasses++; } else { gFailures++; \
        fprintf(stderr, "FAIL %s:%d: ", __FILE__, __LINE__); \
        fprintf(stderr, "%s\n", [[NSString stringWithFormat:@"" __VA_ARGS__] UTF8String]); } \
} while (0)

static NSDate *FixedDate(void) {
    // 2026-12-17 13:05:09 UTC; formatted in the time zone given by the environment (TZ=UTC in run_tests.sh).
    NSDateComponents *c = [[NSDateComponents alloc] init];
    c.year = 2026; c.month = 12; c.day = 17; c.hour = 13; c.minute = 5; c.second = 9;
    NSCalendar *cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = [NSTimeZone timeZoneWithName:@"UTC"];
    return [cal dateFromComponents:c];
}

static void TestDefaults(void) {
    SSCSettings *d = [SSCSettings defaultSettings];
    CHECK(d.enabled, "enabled default");
    CHECK([d.position isEqualToString:@"topRight"], "position default is top right");
    CHECK(d.offsetX == 0 && d.offsetY == 0, "offsets default 0");
    CHECK(d.fontSize == 120, "size default 120");
    CHECK(d.opacity == 90, "opacity default 90");
    CHECK(d.showAMPM && !d.showSeconds && !d.dateAboveTime, "bool defaults");
    CHECK(d.shadow && d.drift, "shadow and drift default on");
}

static void TestDictionaryParsing(void) {
    // Wrong types fall back to defaults.
    SSCSettings *bad = [SSCSettings settingsFromDictionary:@{
        @"enabled": @"yes", @"offsetX": @"12", @"fontSize": @[@1], @"position": @42,
        @"color": @"chartreuse", @"showSeconds": @1, @"customDateFormat": @7 }];
    CHECK(bad.enabled == YES, "string for bool falls back to default");
    CHECK(bad.offsetX == 0, "string for number falls back to default");
    CHECK(bad.fontSize == 120, "array for number falls back to default");
    CHECK([bad.position isEqualToString:@"topRight"], "non-string enum falls back");
    CHECK([bad.color isEqualToString:@"white"], "unknown enum value falls back");
    CHECK(bad.showSeconds == NO, "number 1 is not a valid bool, falls back");
    CHECK([bad.customDateFormat isEqualToString:@"EEE d MMM yyyy"], "non-string custom pattern falls back");

    // Range and step handling.
    SSCSettings *far = [SSCSettings settingsFromDictionary:@{
        @"offsetX": @9999, @"offsetY": @(-9999), @"fontSize": @5, @"opacity": @200 }];
    CHECK(far.offsetX == 300 && far.offsetY == -300, "offsets clamp to +-300");
    CHECK(far.fontSize == 60, "size clamps to 60 minimum");
    CHECK(far.opacity == 100, "opacity clamps to 100");

    SSCSettings *snap = [SSCSettings settingsFromDictionary:@{
        @"offsetX": @37, @"offsetY": @(-44), @"fontSize": @133.6, @"opacity": @25 }];
    CHECK(snap.offsetX == 40, "offset 37 snaps to 40");
    CHECK(snap.offsetY == -40, "offset -44 snaps to -40");
    CHECK(snap.fontSize == 130, "size 133.6 snaps to 130");
    CHECK(snap.opacity == 20 || snap.opacity == 30, "opacity 25 snaps to a step");

    // Custom pattern length cap and empty fallback.
    NSString *longPattern = [@"" stringByPaddingToLength:100 withString:@"E" startingAtIndex:0];
    SSCSettings *longS = [SSCSettings settingsFromDictionary:@{ @"customDateFormat": longPattern }];
    CHECK(longS.customDateFormat.length == 64, "custom pattern capped at 64");
    SSCSettings *emptyS = [SSCSettings settingsFromDictionary:@{ @"customDateFormat": @"   " }];
    CHECK([emptyS.customDateFormat isEqualToString:@"EEE d MMM yyyy"], "blank custom pattern uses default");

    // Non-dictionary input.
    SSCSettings *nonDict = [SSCSettings settingsFromDictionary:(NSDictionary *)@"garbage"];
    CHECK(nonDict.fontSize == 120, "non-dictionary gives defaults");
}

static void TestRoundTrip(void) {
    SSCSettings *s = [SSCSettings defaultSettings];
    s.position = @"bottomLeft";
    s.offsetX = -150;
    s.fontFamily = @"georgia";
    s.fontWeight = @"bold";
    s.fontSize = 180;
    s.timeFormat = @"twelveHour";
    s.showSeconds = YES;
    s.dateFormat = @"custom";
    s.customDateFormat = @"yyyy/MM/dd";
    s.color = @"pink";
    s.opacity = 60;
    SSCSettings *back = [SSCSettings settingsFromDictionary:[s dictionaryRepresentation]];
    CHECK([back.position isEqualToString:@"bottomLeft"] && back.offsetX == -150, "round trip position/offset");
    CHECK([back.fontFamily isEqualToString:@"georgia"] && [back.fontWeight isEqualToString:@"bold"], "round trip font");
    CHECK(back.fontSize == 180 && back.opacity == 60, "round trip numbers");
    CHECK(back.showSeconds && [back.customDateFormat isEqualToString:@"yyyy/MM/dd"], "round trip flags/pattern");
}

static void TestFilesAndCorruption(void) {
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [dir stringByAppendingPathComponent:@"s.plist"];

    NSError *err = nil;
    SSCSettings *missing = [SSCSettings settingsFromPath:path error:&err];
    CHECK(err == nil && missing.fontSize == 120, "missing file: defaults, no error");

    [@"this is not a plist {{{" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    err = nil;
    SSCSettings *corrupt = [SSCSettings settingsFromPath:path error:&err];
    CHECK(err != nil && corrupt.fontSize == 120 && corrupt.enabled, "corrupt file: defaults with error");

    [@{@"fontSize": @200} writeToFile:path atomically:YES];
    err = nil;
    SSCSettings *good = [SSCSettings settingsFromPath:path error:&err];
    CHECK(err == nil && good.fontSize == 200, "valid file loads");

    SSCSettings *save = [SSCSettings defaultSettings];
    save.offsetY = 80;
    CHECK([save saveToPath:path error:&err] && err == nil, "atomic save succeeds");
    SSCSettings *reload = [SSCSettings settingsFromPath:path error:&err];
    CHECK(reload.offsetY == 80, "saved value reloads");

    NSString *badDir = [dir stringByAppendingPathComponent:@"no/such/dir/x.plist"];
    err = nil;
    CHECK(![save saveToPath:badDir error:&err] && err != nil, "save into missing directory reports an error");

    [[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
}

static void TestFormatting(void) {
    NSDate *date = FixedDate();
    NSLocale *us = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US"];
    NSLocale *gb = [[NSLocale alloc] initWithLocaleIdentifier:@"en_GB"];

    SSCSettings *s = [SSCSettings defaultSettings];
    s.timeFormat = @"twentyFourHour";
    CHECK([[SSCSettings timeStringForDate:date settings:s locale:us] isEqualToString:@"13:05"], "24h time");
    s.showSeconds = YES;
    CHECK([[SSCSettings timeStringForDate:date settings:s locale:us] isEqualToString:@"13:05:09"], "24h time with seconds");

    s.timeFormat = @"twelveHour";
    s.showSeconds = NO;
    s.showAMPM = YES;
    NSString *t12 = [SSCSettings timeStringForDate:date settings:s locale:us];
    CHECK([t12 isEqualToString:@"1:05 PM"], "12h time with AM/PM, got %@", t12);
    s.showAMPM = NO;
    CHECK([[SSCSettings timeStringForDate:date settings:s locale:us] isEqualToString:@"1:05"], "12h without AM/PM");

    s.timeFormat = @"automatic";
    NSString *auto12 = [SSCSettings timeStringForDate:date settings:s locale:us];
    NSString *auto24 = [SSCSettings timeStringForDate:date settings:s locale:gb];
    CHECK(auto12.length > 0 && auto24.length > 0, "automatic time non-empty");
    CHECK([auto12 containsString:@"1:05"] || [auto12 containsString:@"01:05"], "automatic US shows 1:05, got %@", auto12);
    CHECK([auto24 containsString:@"13:05"], "automatic GB shows 13:05, got %@", auto24);

    SSCSettings *d = [SSCSettings defaultSettings];
    d.dateFormat = @"iso";
    CHECK([[SSCSettings dateStringForDate:date settings:d locale:gb] isEqualToString:@"2026-12-17"], "ISO date is POSIX regardless of locale");
    d.dateFormat = @"off";
    CHECK([SSCSettings dateStringForDate:date settings:d locale:us] == nil, "date off gives nil");
    d.dateFormat = @"long";
    NSString *long1 = [SSCSettings dateStringForDate:date settings:d locale:us];
    CHECK([long1 containsString:@"Thursday"] || [long1 containsString:@"December"], "long date has weekday or month, got %@", long1);
    d.dateFormat = @"withYear";
    CHECK([[SSCSettings dateStringForDate:date settings:d locale:us] containsString:@"2026"], "withYear contains year");

    d.dateFormat = @"custom";
    d.customDateFormat = @"yyyy";
    CHECK([[SSCSettings dateStringForDate:date settings:d locale:us] isEqualToString:@"2026"], "custom pattern yyyy");
    d.customDateFormat = @"";
    NSString *fallback = [SSCSettings dateStringForDate:date settings:d locale:us];
    CHECK(fallback.length > 0, "empty custom pattern falls back to a non-empty date");
    d.customDateFormat = @"'unterminated";
    NSString *weird = [SSCSettings dateStringForDate:date settings:d locale:us];
    CHECK(weird.length > 0, "odd custom pattern still yields text");

    [SSCSettings invalidateFormatterCache];
    CHECK([[SSCSettings timeStringForDate:date settings:s locale:us] length] > 0, "formatting works after cache invalidation");
}

static void TestOptions(void) {
    CHECK([SSCSettings optionsForKey:@"position"].count == 9, "nine positions");
    CHECK([SSCSettings optionsForKey:@"fontFamily"].count == 7, "seven font families");
    CHECK([SSCSettings optionsForKey:@"fontWeight"].count == 7, "seven weights");
    CHECK([SSCSettings optionsForKey:@"color"].count == 9, "nine colours");
    CHECK([SSCSettings optionsForKey:@"dateFormat"].count == 7, "seven date formats");
    CHECK([SSCSettings optionsForKey:@"nope"].count == 0, "unknown key yields empty list");
    // Every option key must be accepted by the parser (no option the parser would reject).
    for (NSString *k in @[@"position", @"fontFamily", @"fontWeight", @"timeFormat", @"dateFormat", @"color"]) {
        for (NSDictionary *opt in [SSCSettings optionsForKey:k]) {
            SSCSettings *s = [SSCSettings settingsFromDictionary:@{ k: opt[@"key"] }];
            NSString *stored = [s valueForKey:k];
            CHECK([stored isEqualToString:opt[@"key"]], "option %@=%@ round-trips", k, opt[@"key"]);
        }
    }
}

int main(void) {
    @autoreleasepool {
        TestDefaults();
        TestDictionaryParsing();
        TestRoundTrip();
        TestFilesAndCorruption();
        TestFormatting();
        TestOptions();
        printf("%d passed, %d failed\n", gPasses, gFailures);
        return gFailures == 0 ? 0 : 1;
    }
}
