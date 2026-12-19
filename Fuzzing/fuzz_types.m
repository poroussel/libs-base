/* Small parsers: Objective-C type strings (also sent by Distributed
 * Objects peers), NSRectFromString() and friends, UUIDs, time zone and
 * locale names, key paths, class and selector names.
 *
 * Known bug, avoided unless built with -DFUZZ_KNOWN_BUGS: libobjc2 calls
 * abort() for malformed type strings, so those are not parsed.
 */
#include "fuzz_ops.h"
static void
fuzz_one(NSData *data)
{
  unsigned	mode;
  NSString	*s;
  const char	*c;

  if ([data length] < 2) return;
  mode = *(const uint8_t*)[data bytes] % 8;
  s = [[[NSString alloc] initWithData: [data subdataWithRange: NSMakeRange(1, [data length] - 1)] encoding: NSISOLatin1StringEncoding] autorelease];
  c = [s cStringUsingEncoding: NSISOLatin1StringEncoding];
  if (c == 0 || strlen(c) == 0) return;
#ifndef	FUZZ_KNOWN_BUGS
  /* Malformed type strings make libobjc2 abort(). */
  if (mode < 2) return;
#endif
  switch (mode)
    {
      case 0:
	{
	  NSMethodSignature	*m = [NSMethodSignature signatureWithObjCTypes: c];
	  NSUInteger		i;

	  for (i = 0; i < [m numberOfArguments]; i++) [m getArgumentTypeAtIndex: i];
	  [m methodReturnLength]; [m methodReturnType]; [m frameLength]; [m isOneway];
	  break;
	}
      case 1:
	{
	  NSUInteger	z, a;

	  NSGetSizeAndAlignment(c, &z, &a);
	  break;
	}
      case 2: NSRectFromString(s); NSPointFromString(s); NSSizeFromString(s); NSRangeFromString(s); break;
      case 3: [[[[NSUUID alloc] initWithUUIDString: s] autorelease] UUIDString]; break;
      case 4: [[NSTimeZone timeZoneWithName: s] secondsFromGMT]; [[NSTimeZone timeZoneWithAbbreviation: s] name]; break;
      case 5: [NSLocale canonicalLocaleIdentifierFromString: s]; [[NSLocale componentsFromLocaleIdentifier: s] description]; [[[[NSLocale alloc] initWithLocaleIdentifier: s] autorelease] objectForKey: NSLocaleLanguageCode]; break;
      case 6:
	{
	  NSMutableDictionary	*d = [NSMutableDictionary dictionary];

	  [d setObject: [NSArray arrayWithObjects: @"b", @"a", [NSNumber numberWithInt: 3], nil] forKey: @"a"];
	  [d setObject: [NSDictionary dictionaryWithObject: @"x" forKey: @"b"] forKey: @"d"];
	  [[d valueForKeyPath: s] description];
	  [d setValue: @"v" forKeyPath: s];
	  break;
	}
      case 7: NSClassFromString(s); NSSelectorFromString(s); [NSHost hostWithAddress: s]; break;
    }
}
