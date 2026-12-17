// SSCSettings: the clock's configuration. Foundation only, so it compiles for the
// tweak, the settings app and the macOS unit tests.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Plist written by the settings app and read by the tweak.
extern NSString *const SSCSettingsPath;
// Darwin notifications (notify_post / notify_register_dispatch).
extern NSString *const SSCChangedNotifyName;
extern NSString *const SSCPreviewNotifyName;

extern const NSInteger SSCCustomDateMaxLength;

@interface SSCSettings : NSObject <NSCopying>

@property (nonatomic) BOOL enabled;
@property (nonatomic, copy) NSString *position;          // topLeft ... bottomRight
@property (nonatomic) NSInteger offsetX;                 // -300..300, step 10
@property (nonatomic) NSInteger offsetY;                 // -300..300, step 10
@property (nonatomic, copy) NSString *fontFamily;        // system, rounded, serif, monospaced, helveticaNeue, avenirNext, georgia
@property (nonatomic, copy) NSString *fontWeight;        // ultralight ... bold
@property (nonatomic) NSInteger fontSize;                // 60..240, step 10
@property (nonatomic, copy) NSString *timeFormat;        // automatic, twelveHour, twentyFourHour
@property (nonatomic) BOOL showSeconds;
@property (nonatomic) BOOL showAMPM;                     // 12-hour only
@property (nonatomic, copy) NSString *dateFormat;        // off, long, withYear, shortWeekday, numeric, iso, custom
@property (nonatomic, copy) NSString *customDateFormat;  // used when dateFormat is custom, max 64 chars
@property (nonatomic) BOOL dateAboveTime;
@property (nonatomic, copy) NSString *color;             // white ... pink
@property (nonatomic) NSInteger opacity;                 // 20..100, step 10 (percent)
@property (nonatomic) BOOL shadow;
@property (nonatomic) BOOL drift;

+ (instancetype)defaultSettings;

// Parse a property-list dictionary. Missing, wrong-typed or out-of-range values fall back
// to defaults or are clamped. Never fails.
+ (instancetype)settingsFromDictionary:(NSDictionary *)dictionary;
- (NSDictionary *)dictionaryRepresentation;

// Missing file: defaults, no error. Unreadable or corrupt file: defaults, error set.
+ (instancetype)settingsFromPath:(NSString *)path error:(NSError * _Nullable * _Nullable)error;
// Writes atomically. Returns NO and an error if the write fails.
- (BOOL)saveToPath:(NSString *)path error:(NSError * _Nullable * _Nullable)error;

// Option lists for UI: array of @{@"key": ..., @"title": ...}. Keys are the stored values.
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)optionsForKey:(NSString *)key;

// Formatting. Pure functions of (date, settings, locale). Results never empty for time.
+ (NSString *)timeStringForDate:(NSDate *)date settings:(SSCSettings *)settings locale:(NSLocale *)locale;
// nil when dateFormat is "off".
+ (nullable NSString *)dateStringForDate:(NSDate *)date settings:(SSCSettings *)settings locale:(NSLocale *)locale;
// Pattern actually used for the date (nil when off). Exposed for tests.
+ (nullable NSString *)datePatternForSettings:(SSCSettings *)settings locale:(NSLocale *)locale;
+ (NSString *)timePatternForSettings:(SSCSettings *)settings locale:(NSLocale *)locale;
// Call on locale, time zone or clock change.
+ (void)invalidateFormatterCache;

@end

NS_ASSUME_NONNULL_END
