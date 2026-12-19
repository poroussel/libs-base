/* NSNumberFormatter: "<mode><format>\n<string to parse>" */
#include "fuzz_ops.h"
static void
fuzz_one(NSData *data)
{
  static double	v[] = { 0, -0.0, 1, -1, 0.5, 1234567.891, -1e15, 1e300, 1e-300, 0.005 };
  NSNumberFormatter	*f = [[[NSNumberFormatter alloc] init] autorelease];
  unsigned	mode, i;
  NSArray	*a;
  NSString	*s;

  if ([data length] < 2) return;
  mode = *(const uint8_t*)[data bytes];
  s = [[[NSString alloc] initWithData: [data subdataWithRange: NSMakeRange(1, [data length] - 1)] encoding: NSUTF8StringEncoding] autorelease];
  if (s == nil) return;
  a = [s componentsSeparatedByString: @"\n"];
  [f setLocale: [[[NSLocale alloc] initWithLocaleIdentifier: @"en_US"] autorelease]];
  [f setFormatterBehavior: (mode & 1) ? NSNumberFormatterBehavior10_0 : NSNumberFormatterBehavior10_4];
  if (!(mode & 1)) [f setNumberStyle: (mode >> 4) % 7];
  if (mode & 2) [f setFormat: [a objectAtIndex: 0]]; else [f setPositiveFormat: [a objectAtIndex: 0]];
  if (mode & 4) [f setNegativeFormat: [a lastObject]];
  if (mode & 8) { [f setAllowsFloats: NO]; [f setLocalizesFormat: YES]; }
  for (i = 0; i < sizeof(v)/sizeof(*v); i++)
    {
      NSNumber	*n = [NSNumber numberWithDouble: v[i]];

      NS_DURING { [f stringFromNumber: n]; [f stringForObjectValue: n]; [f attributedStringForObjectValue: n withDefaultAttributes: nil]; } NS_HANDLER NS_ENDHANDLER
    }
  [f stringForObjectValue: [NSDecimalNumber notANumber]];
  [f stringForObjectValue: [NSDecimalNumber decimalNumberWithString: @"-123456789012345678901234567890.12345"]];
  {
    id		obj = nil;
    NSString	*e = nil;

    [f getObjectValue: &obj forString: [a lastObject] errorDescription: &e]; [obj description];
    [f numberFromString: [a lastObject]];
    [f isPartialStringValid: [a lastObject] newEditingString: &e errorDescription: &e];
  }
  [f positiveFormat]; [f negativeFormat]; [f format]; [[f copy] release];
}
