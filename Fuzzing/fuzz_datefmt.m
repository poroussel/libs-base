/* NSDateFormatter and NSISO8601DateFormatter: "<mode><format>\n<date>" */
#include "fuzz_ops.h"
static void
fuzz_one(NSData *data)
{
  static double	v[] = { 0, -1e9, 1e9, 1e12, -1e12, 1e17, -63114076800.0, 0.999 };
  NSDateFormatter *f;
  unsigned	mode, i;
  NSArray	*a;
  NSString	*s, *e = nil;
  id		obj = nil;

  if ([data length] < 2) return;
  mode = *(const uint8_t*)[data bytes];
  s = [[[NSString alloc] initWithData: [data subdataWithRange: NSMakeRange(1, [data length] - 1)] encoding: NSUTF8StringEncoding] autorelease];
  if (s == nil) return;
  a = [s componentsSeparatedByString: @"\n"];
  if (mode & 1)
    f = [[[NSDateFormatter alloc] initWithDateFormat: [a objectAtIndex: 0] allowNaturalLanguage: (mode & 2) != 0] autorelease];
  else
    f = [[[NSDateFormatter alloc] init] autorelease];
  [f setLocale: [[[NSLocale alloc] initWithLocaleIdentifier: @"en_US_POSIX"] autorelease]];
  [f setTimeZone: [NSTimeZone timeZoneForSecondsFromGMT: 3600]];
  if (mode & 4) [f setDateFormat: [NSDateFormatter dateFormatFromTemplate: [a objectAtIndex: 0] options: 0 locale: [f locale]]]; else [f setDateFormat: [a objectAtIndex: 0]];
  [f setLenient: (mode & 8) != 0];
  for (i = 0; i < sizeof(v)/sizeof(*v); i++)
    {
      NSDate	*d = [NSDate dateWithTimeIntervalSinceReferenceDate: v[i]];

      NS_DURING [f stringFromDate: d]; [f stringForObjectValue: d]; NS_HANDLER NS_ENDHANDLER
    }
  [[f dateFromString: [a lastObject]] description];
  [f getObjectValue: &obj forString: [a lastObject] errorDescription: &e];
  [[NSDate dateWithString: [a lastObject]] description];
  if (mode & 2) [[NSDate dateWithNaturalLanguageString: [a lastObject]] description];
  {
    NSISO8601DateFormatter	*i8 = [[[NSISO8601DateFormatter alloc] init] autorelease];

    [i8 setFormatOptions: [s hash] & 0xfff];
    [[i8 dateFromString: [a lastObject]] description];
    [i8 stringFromDate: [NSDate dateWithTimeIntervalSinceReferenceDate: v[mode % 8]]];
  }
}
