#import "SSCSettings.h"

NSString *const SSCSettingsPath = @"/var/mobile/Library/Preferences/com.yuugo.screensaverclock.plist";
NSString *const SSCChangedNotifyName = @"com.yuugo.screensaverclock.changed";
NSString *const SSCPreviewNotifyName = @"com.yuugo.screensaverclock.preview";
const NSInteger SSCCustomDateMaxLength = 64;

static NSString *const SSCErrorDomain = @"com.yuugo.screensaverclock.settings";
static NSString *const SSCDefaultCustomDate = @"EEE d MMM yyyy";
static NSString *const SSCFallbackDatePattern = @"EEEEdMMMM";

#pragma mark - Enumerations

static NSArray<NSString *> *SSCPositionKeys(void) {
    return @[@"topLeft", @"topCenter", @"topRight",
             @"middleLeft", @"middleCenter", @"middleRight",
             @"bottomLeft", @"bottomCenter", @"bottomRight"];
}

static NSArray<NSString *> *SSCFontKeys(void) {
    return @[@"system", @"rounded", @"serif", @"monospaced", @"helveticaNeue", @"avenirNext", @"georgia"];
}

static NSArray<NSString *> *SSCWeightKeys(void) {
    return @[@"ultralight", @"thin", @"light", @"regular", @"medium", @"semibold", @"bold"];
}

static NSArray<NSString *> *SSCTimeFormatKeys(void) {
    return @[@"automatic", @"twelveHour", @"twentyFourHour"];
}

static NSArray<NSString *> *SSCDateFormatKeys(void) {
    return @[@"off", @"long", @"withYear", @"shortWeekday", @"numeric", @"iso", @"custom"];
}

static NSArray<NSString *> *SSCColorKeys(void) {
    return @[@"white", @"warmWhite", @"yellow", @"orange", @"red", @"green", @"cyan", @"blue", @"pink"];
}

#pragma mark - Value helpers

static BOOL SSCIsBoolValue(id v) {
    return [v isKindOfClass:[NSNumber class]] && CFGetTypeID((__bridge CFTypeRef)v) == CFBooleanGetTypeID();
}

static BOOL SSCIsNumberValue(id v) {
    return [v isKindOfClass:[NSNumber class]] && !SSCIsBoolValue(v);
}

static BOOL SSCBoolFrom(id v, BOOL fallback) {
    return SSCIsBoolValue(v) ? [v boolValue] : fallback;
}

// Snap to the nearest step, then clamp. Non-numbers give the fallback.
static NSInteger SSCStepFrom(id v, NSInteger fallback, NSInteger min, NSInteger max, NSInteger step) {
    if (!SSCIsNumberValue(v)) {
        return fallback;
    }
    double d = [v doubleValue];
    if (d != d) { // NaN
        return fallback;
    }
    double snapped = round(d / (double)step) * (double)step;
    if (snapped < (double)min) snapped = (double)min;
    if (snapped > (double)max) snapped = (double)max;
    return (NSInteger)snapped;
}

static NSString *SSCEnumFrom(id v, NSArray<NSString *> *allowed, NSString *fallback) {
    if (![v isKindOfClass:[NSString class]]) {
        return fallback;
    }
    return [allowed containsObject:v] ? v : fallback;
}

static NSString *SSCCustomFrom(id v, NSString *fallback) {
    if (![v isKindOfClass:[NSString class]]) {
        return fallback;
    }
    NSString *trimmed = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        return fallback;
    }
    if (trimmed.length > (NSUInteger)SSCCustomDateMaxLength) {
        trimmed = [trimmed substringToIndex:(NSUInteger)SSCCustomDateMaxLength];
    }
    return trimmed;
}

#pragma mark - SSCSettings

@implementation SSCSettings

+ (instancetype)defaultSettings {
    SSCSettings *s = [[SSCSettings alloc] init];
    s.enabled = YES;
    s.position = @"topRight";
    s.offsetX = 0;
    s.offsetY = 0;
    s.fontFamily = @"system";
    s.fontWeight = @"thin";
    s.fontSize = 120;
    s.timeFormat = @"automatic";
    s.showSeconds = NO;
    s.showAMPM = YES;
    s.dateFormat = @"long";
    s.customDateFormat = SSCDefaultCustomDate;
    s.dateAboveTime = NO;
    s.color = @"white";
    s.opacity = 90;
    s.shadow = YES;
    s.drift = YES;
    return s;
}

+ (instancetype)settingsFromDictionary:(NSDictionary *)dictionary {
    SSCSettings *s = [self defaultSettings];
    if (![dictionary isKindOfClass:[NSDictionary class]]) {
        return s;
    }
    NSDictionary *d = dictionary;
    s.enabled = SSCBoolFrom(d[@"enabled"], s.enabled);
    s.position = SSCEnumFrom(d[@"position"], SSCPositionKeys(), s.position);
    s.offsetX = SSCStepFrom(d[@"offsetX"], s.offsetX, -300, 300, 10);
    s.offsetY = SSCStepFrom(d[@"offsetY"], s.offsetY, -300, 300, 10);
    s.fontFamily = SSCEnumFrom(d[@"fontFamily"], SSCFontKeys(), s.fontFamily);
    s.fontWeight = SSCEnumFrom(d[@"fontWeight"], SSCWeightKeys(), s.fontWeight);
    s.fontSize = SSCStepFrom(d[@"fontSize"], s.fontSize, 60, 240, 10);
    s.timeFormat = SSCEnumFrom(d[@"timeFormat"], SSCTimeFormatKeys(), s.timeFormat);
    s.showSeconds = SSCBoolFrom(d[@"showSeconds"], s.showSeconds);
    s.showAMPM = SSCBoolFrom(d[@"showAMPM"], s.showAMPM);
    s.dateFormat = SSCEnumFrom(d[@"dateFormat"], SSCDateFormatKeys(), s.dateFormat);
    s.customDateFormat = SSCCustomFrom(d[@"customDateFormat"], s.customDateFormat);
    s.dateAboveTime = SSCBoolFrom(d[@"dateAboveTime"], s.dateAboveTime);
    s.color = SSCEnumFrom(d[@"color"], SSCColorKeys(), s.color);
    s.opacity = SSCStepFrom(d[@"opacity"], s.opacity, 20, 100, 10);
    s.shadow = SSCBoolFrom(d[@"shadow"], s.shadow);
    s.drift = SSCBoolFrom(d[@"drift"], s.drift);
    return s;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"enabled": @(self.enabled),
        @"position": self.position,
        @"offsetX": @(self.offsetX),
        @"offsetY": @(self.offsetY),
        @"fontFamily": self.fontFamily,
        @"fontWeight": self.fontWeight,
        @"fontSize": @(self.fontSize),
        @"timeFormat": self.timeFormat,
        @"showSeconds": @(self.showSeconds),
        @"showAMPM": @(self.showAMPM),
        @"dateFormat": self.dateFormat,
        @"customDateFormat": self.customDateFormat,
        @"dateAboveTime": @(self.dateAboveTime),
        @"color": self.color,
        @"opacity": @(self.opacity),
        @"shadow": @(self.shadow),
        @"drift": @(self.drift),
    };
}

+ (instancetype)settingsFromPath:(NSString *)path error:(NSError **)error {
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return [self defaultSettings];
    }
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:error];
    if (!data) {
        return [self defaultSettings];
    }
    NSError *parseError = nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data
                                                         options:NSPropertyListImmutable
                                                          format:NULL
                                                           error:&parseError];
    if (![plist isKindOfClass:[NSDictionary class]]) {
        if (error) {
            *error = parseError ?: [NSError errorWithDomain:SSCErrorDomain code:1
                                                   userInfo:@{NSLocalizedDescriptionKey: @"Settings file is not a dictionary."}];
        }
        return [self defaultSettings];
    }
    return [self settingsFromDictionary:plist];
}

- (BOOL)saveToPath:(NSString *)path error:(NSError **)error {
    NSError *serializeError = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:[self dictionaryRepresentation]
                                                              format:NSPropertyListXMLFormat_v1_0
                                                             options:0
                                                               error:&serializeError];
    if (!data) {
        if (error) *error = serializeError;
        return NO;
    }
    // NSDataWritingAtomic writes to a temporary file and renames it, so a failed write
    // never leaves a truncated plist behind.
    return [data writeToFile:path options:NSDataWritingAtomic error:error];
}

- (id)copyWithZone:(NSZone *)zone {
    return [SSCSettings settingsFromDictionary:[self dictionaryRepresentation]];
}

#pragma mark - Options

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)optionsForKey:(NSString *)key {
    NSDictionary<NSString *, NSArray<NSDictionary<NSString *, NSString *> *> *> *table = @{
        @"position": @[
            @{@"key": @"topLeft", @"title": @"Top left"}, @{@"key": @"topCenter", @"title": @"Top centre"},
            @{@"key": @"topRight", @"title": @"Top right"}, @{@"key": @"middleLeft", @"title": @"Middle left"},
            @{@"key": @"middleCenter", @"title": @"Middle centre"}, @{@"key": @"middleRight", @"title": @"Middle right"},
            @{@"key": @"bottomLeft", @"title": @"Bottom left"}, @{@"key": @"bottomCenter", @"title": @"Bottom centre"},
            @{@"key": @"bottomRight", @"title": @"Bottom right"}],
        @"fontFamily": @[
            @{@"key": @"system", @"title": @"System"}, @{@"key": @"rounded", @"title": @"Rounded"},
            @{@"key": @"serif", @"title": @"Serif"}, @{@"key": @"monospaced", @"title": @"Monospaced"},
            @{@"key": @"helveticaNeue", @"title": @"Helvetica Neue"}, @{@"key": @"avenirNext", @"title": @"Avenir Next"},
            @{@"key": @"georgia", @"title": @"Georgia"}],
        @"fontWeight": @[
            @{@"key": @"ultralight", @"title": @"Ultralight"}, @{@"key": @"thin", @"title": @"Thin"},
            @{@"key": @"light", @"title": @"Light"}, @{@"key": @"regular", @"title": @"Regular"},
            @{@"key": @"medium", @"title": @"Medium"}, @{@"key": @"semibold", @"title": @"Semibold"},
            @{@"key": @"bold", @"title": @"Bold"}],
        @"timeFormat": @[
            @{@"key": @"automatic", @"title": @"Automatic (region)"}, @{@"key": @"twelveHour", @"title": @"12-hour"},
            @{@"key": @"twentyFourHour", @"title": @"24-hour"}],
        @"dateFormat": @[
            @{@"key": @"off", @"title": @"Off"}, @{@"key": @"long", @"title": @"Long (Monday 1 January)"},
            @{@"key": @"withYear", @"title": @"With year"}, @{@"key": @"shortWeekday", @"title": @"Short weekday"},
            @{@"key": @"numeric", @"title": @"Numeric"}, @{@"key": @"iso", @"title": @"ISO yyyy-MM-dd"},
            @{@"key": @"custom", @"title": @"Custom pattern"}],
        @"color": @[
            @{@"key": @"white", @"title": @"White"}, @{@"key": @"warmWhite", @"title": @"Warm white"},
            @{@"key": @"yellow", @"title": @"Yellow"}, @{@"key": @"orange", @"title": @"Orange"},
            @{@"key": @"red", @"title": @"Red"}, @{@"key": @"green", @"title": @"Green"},
            @{@"key": @"cyan", @"title": @"Cyan"}, @{@"key": @"blue", @"title": @"Blue"},
            @{@"key": @"pink", @"title": @"Pink"}],
    };
    return table[key] ?: @[];
}

#pragma mark - Formatting

static NSMutableDictionary<NSString *, NSDateFormatter *> *SSCFormatterCache(void) {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSMutableDictionary dictionary];
    });
    return cache;
}

static NSDateFormatter *SSCFormatterFor(NSString *pattern, NSLocale *locale) {
    NSString *key = [NSString stringWithFormat:@"%@|%@", pattern, locale.localeIdentifier];
    @synchronized (SSCFormatterCache()) {
        NSDateFormatter *formatter = SSCFormatterCache()[key];
        if (!formatter) {
            formatter = [[NSDateFormatter alloc] init];
            formatter.locale = locale;
            formatter.dateFormat = pattern;
            SSCFormatterCache()[key] = formatter;
        }
        return formatter;
    }
}

+ (void)invalidateFormatterCache {
    @synchronized (SSCFormatterCache()) {
        [SSCFormatterCache() removeAllObjects];
    }
}

+ (NSString *)timePatternForSettings:(SSCSettings *)s locale:(NSLocale *)locale {
    BOOL seconds = s.showSeconds;
    if ([s.timeFormat isEqualToString:@"twentyFourHour"]) {
        return seconds ? @"HH:mm:ss" : @"HH:mm";
    }
    if ([s.timeFormat isEqualToString:@"twelveHour"]) {
        NSString *base = seconds ? @"h:mm:ss" : @"h:mm";
        return s.showAMPM ? [base stringByAppendingString:@" a"] : base;
    }
    NSString *template = seconds ? @"jmmss" : @"jmm";
    NSString *pattern = [NSDateFormatter dateFormatFromTemplate:template options:0 locale:locale];
    return pattern.length ? pattern : (seconds ? @"HH:mm:ss" : @"HH:mm");
}

+ (NSString *)timeStringForDate:(NSDate *)date settings:(SSCSettings *)settings locale:(NSLocale *)locale {
    NSString *pattern = [self timePatternForSettings:settings locale:locale];
    NSString *out = nil;
    @try {
        out = [SSCFormatterFor(pattern, locale) stringFromDate:date];
    } @catch (NSException *exception) {
        out = nil;
    }
    return out.length ? out : [SSCFormatterFor(@"HH:mm", locale) stringFromDate:date];
}

+ (NSString *)datePatternForSettings:(SSCSettings *)s locale:(NSLocale *)locale {
    NSString *key = s.dateFormat;
    if ([key isEqualToString:@"off"]) {
        return nil;
    }
    if ([key isEqualToString:@"iso"]) {
        return @"yyyy-MM-dd";
    }
    if ([key isEqualToString:@"custom"]) {
        return SSCCustomFrom(s.customDateFormat, SSCDefaultCustomDate);
    }
    NSString *template = @"EEEEdMMMM";
    if ([key isEqualToString:@"withYear"]) template = @"EEEEdMMMMyyyy";
    else if ([key isEqualToString:@"shortWeekday"]) template = @"EEEdMMM";
    else if ([key isEqualToString:@"numeric"]) template = @"yMd";
    NSString *pattern = [NSDateFormatter dateFormatFromTemplate:template options:0 locale:locale];
    return pattern.length ? pattern : SSCFallbackDatePattern;
}

+ (NSString *)dateStringForDate:(NSDate *)date settings:(SSCSettings *)settings locale:(NSLocale *)locale {
    NSString *pattern = [self datePatternForSettings:settings locale:locale];
    if (!pattern) {
        return nil;
    }
    // ISO always uses POSIX digits and separators, whatever the region.
    NSLocale *useLocale = [settings.dateFormat isEqualToString:@"iso"]
        ? [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"]
        : locale;
    NSString *out = nil;
    @try {
        out = [SSCFormatterFor(pattern, useLocale) stringFromDate:date];
    } @catch (NSException *exception) {
        out = nil;
    }
    if (out.length == 0) {
        // Custom pattern produced nothing (or threw): fall back to the default long date.
        NSString *fallback = [NSDateFormatter dateFormatFromTemplate:SSCFallbackDatePattern options:0 locale:locale];
        out = [SSCFormatterFor(fallback.length ? fallback : SSCFallbackDatePattern, locale) stringFromDate:date];
    }
    return out;
}

@end
