/* NSString and NSMutableString: the same operations on an 8-bit (GSCString),
 * a UTF-16 (GSUnicodeString) and a plain NSString subclass must give the
 * same results.  Input: mode byte, then bytes of the string (Latin-1, or
 * UTF-16 if bit 0 is set), then NUL and the operations.
 *
 * Known bugs and differences, avoided unless built with
 * -DFUZZ_KNOWN_BUGS:
 * - +stringWithCharacters:length: drops a leading U+FEFF or U+FFFE (and
 *   swaps the bytes of the rest for the latter);
 * - literal, case insensitive comparison of a UTF-16 string with an 8-bit
 *   one does not match accented letters;
 * - the generic code of NSString uses other case tables, and another order
 *   for diacritic insensitive comparisons.
 * -longLongValue and -intValue of the plain subclass still differ for
 * numbers out of range.
 */
#include "fuzz_ops.h"

/* Uses only the generic code of NSString. */
@interface PlainString : NSString
{ unichar *c; NSUInteger n; }
@end
@implementation PlainString
- (id) initWithString: (NSString*)s
{
  n = [s length]; c = malloc(n * 2 + 2); [s getCharacters: c range: NSMakeRange(0, n)];
  return self;
}
- (void) dealloc { free(c); [super dealloc]; }
- (NSUInteger) length { return n; }
- (unichar) characterAtIndex: (NSUInteger)i
{
  if (i >= n) [NSException raise: NSRangeException format: @"index"];
  return c[i];
}
@end

static BOOL
sameText(NSString *a, NSString *b)
{
  NSUInteger	i, n = [a length];

  if (n != [b length]) return NO;
  for (i = 0; i < n; i++)
    if ([a characterAtIndex: i] != [b characterAtIndex: i]) return NO;
  return YES;
}

static id
run(NSString *s, NSString *arg, unsigned op, NSUInteger opt, NSRange r)
{
  id	v = nil;

  NS_DURING
    switch (op)
      {
	case 0: v = NSStringFromRange([s rangeOfString: arg options: opt range: r]); break;
	case 1: v = [NSNumber numberWithInt: [s compare: arg options: opt range: r]]; break;
	case 2: v = [s uppercaseString]; break;
	case 3: v = [s lowercaseString]; break;
	case 4: v = [s capitalizedString]; break;
	case 5: v = [s pathComponents]; break;
	case 6: v = [s stringByDeletingLastPathComponent]; break;
	case 7: v = [s lastPathComponent]; break;
	case 8: v = [s pathExtension]; break;
	case 9: v = [s stringByAppendingPathComponent: arg]; break;
	case 10: v = [s stringByStandardizingPath]; break;
	case 11: v = [s componentsSeparatedByString: arg]; break;
	case 12: v = [s stringByReplacingOccurrencesOfString: arg withString: @"\u00e9-" options: opt & ~NSRegularExpressionSearch range: r]; break;
	case 13: v = [s decomposedStringWithCanonicalMapping]; break;
	case 14: v = [s precomposedStringWithCompatibilityMapping]; break;
	case 15: v = [NSNumber numberWithDouble: [s doubleValue]]; break;
	case 16: v = [NSNumber numberWithLongLong: [s longLongValue]]; break;
	case 17: v = [NSNumber numberWithInt: [s intValue]]; break;
	case 18: { NSUInteger a, b, c; [s getLineStart: &a end: &b contentsEnd: &c forRange: r];
	  v = [NSString stringWithFormat: @"%d %d %d", (int)a, (int)b, (int)c]; break; }
	case 19: v = [s stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]]; break;
	case 20: v = [s commonPrefixWithString: arg options: opt]; break;
	case 21: v = [s stringByPaddingToLength: r.location + 3 withString: [arg length] ? arg : @"x" startingAtIndex: 0]; break;
	case 22: v = [s dataUsingEncoding: NSUTF8StringEncoding]; break;
	case 23: v = [s dataUsingEncoding: NSASCIIStringEncoding allowLossyConversion: YES]; break;
	case 24: v = NSStringFromRange([s rangeOfComposedCharacterSequenceAtIndex: r.location]); break;
	case 25: v = [NSNumber numberWithBool: [s hasPrefix: arg]]; break;
	case 26: v = [NSNumber numberWithBool: [s hasSuffix: arg]]; break;
	case 27: v = [NSNumber numberWithBool: [s boolValue]]; break;
	case 28: v = [s stringByAddingPercentEscapesUsingEncoding: NSUTF8StringEncoding]; break;
	case 29: v = [s stringByReplacingPercentEscapesUsingEncoding: NSUTF8StringEncoding]; break;
	case 30: v = [NSNumber numberWithUnsignedInteger: [s hash]]; break;
	case 31: v = NSStringFromRange([s rangeOfCharacterFromSet: [NSCharacterSet alphanumericCharacterSet] options: opt & (NSBackwardsSearch|NSAnchoredSearch) range: r]); break;
	case 32: v = [s stringByFoldingWithOptions: opt & (1|128|256) locale: nil]; break;
	case 33: v = [s substringWithRange: r]; break;
	case 34: v = [s stringByAbbreviatingWithTildeInPath]; break;
	case 35: v = [s stringByAppendingPathExtension: arg]; break;
	case 36: v = [s stringByDeletingPathExtension]; break;
	case 37: v = NSStringFromRange([s lineRangeForRange: r]); break;
	case 38: v = [s propertyList]; break;
	case 39: v = [s propertyListFromStringsFileFormat]; break;
      }
  NS_HANDLER
    v = [@"raised " stringByAppendingString: [localException name]];
  NS_ENDHANDLER
  return v == nil ? (id)@"nil" : v;
}

static void
fuzz_one(NSData *data)
{
  const uint8_t	*b = [data bytes];
  size_t	n = [data length], i;
  unichar	u[256];
  NSUInteger	len = 0;
  BOOL		wide;
  Ops		o;
  NSString	*s[3];
  int		steps = 0;

  if (n < 2) return;
  wide = b[0] & 1;
  for (i = 1; i < n && len < 256;)
    {
      if (wide) { if (i + 1 >= n) break; u[len] = (b[i] << 8) | b[i+1]; i += 2; }
      else u[len] = b[i++];
      if (u[len] == 0) break;
#ifndef	FUZZ_KNOWN_BUGS
      /* Swallowed at the start of a string by +stringWithCharacters:length: */
      if (u[len] == 0xfeff || u[len] == 0xfffe) u[len] = 'b';
#endif
      len++;
    }
  o.p = b + i; o.n = n - i;
  s[1] = [NSMutableString string];
  [(NSMutableString*)s[1] appendString: [NSString stringWithFormat: @"%C", (unichar)0x3b1]];
  [(NSMutableString*)s[1] appendString: [NSString stringWithCharacters: u length: len]];
  [(NSMutableString*)s[1] deleteCharactersInRange: NSMakeRange(0, 1)];
  s[0] = [NSString stringWithCharacters: u length: len];
  s[2] = [[[PlainString alloc] initWithString: s[0]] autorelease];
  while (o.n > 0 && steps++ < 12)
    {
      unsigned	op = op8(&o) % 40;
      NSUInteger opt = op8(&o) & (1|2|4|8|64|128);
      NSRange	r = opRange(&o, len);
      NSRange	ar = opRange(&o, len);
      NSString	*arg = [s[0] substringWithRange: NSMakeRange(ar.location, ar.length % 8 > ar.length ? ar.length : ar.length % 8)];
      id	v[3];
      int	k, classes = 3;

      if (op == 12) opt &= ~8; 
#ifndef	FUZZ_KNOWN_BUGS
      /* Literal, case insensitive comparison of UTF-16 with Latin-1. */
      if ((opt & 3) == 3) opt &= ~2;
      /* The generic code uses ICU, with another order or other tables. */
      if ((op == 1 && (opt & 128)) || (op >= 2 && op <= 4)) classes = 2;
#endif
      for (k = 0; k < classes; k++) v[k] = run(s[k], arg, op, opt, r);
      for (k = 1; k < classes; k++)
	CHECK([v[0] isKindOfClass: [NSString class]]
	  ? ([v[k] isKindOfClass: [NSString class]] && sameText(v[0], v[k]))
	  : ([v[0] isEqual: v[k]] || ([v[0] isKindOfClass: [NSNumber class]]
	     && [v[0] doubleValue] != [v[0] doubleValue])),
	  "op %u opt %u range %d,%d arg %s: class %d gives %s not %s", op,
	  (unsigned)opt, (int)r.location, (int)r.length,
	  [[arg description] UTF8String], k,
	  [[v[k] description] UTF8String], [[v[0] description] UTF8String]);
    }
}
