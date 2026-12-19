/*
 * -intValue, -integerValue and -longLongValue of numbers out of range: the
 * classes of NSString gave different results, none of them the documented
 * INT_MAX, INT_MIN and so on.  GSString also looked at 20 characters only,
 * so it got zero for a number after 20 leading zeros.  Found by comparing
 * the classes.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include <limits.h>

/* Uses what NSString itself implements. */
@interface	Plain : NSString
{
  NSString	*s;
}
@end
@implementation	Plain
- (id) initWithString: (NSString*)o
{
  s = [o copy];
  return self;
}
- (void) dealloc
{
  [s release];
  [super dealloc];
}
- (NSUInteger) length
{
  return [s length];
}
- (unichar) characterAtIndex: (NSUInteger)i
{
  return [s characterAtIndex: i];
}
@end

static BOOL
gives(NSString *s, int i, long long l)
{
  unichar	euro = 0x20ac;
  NSString	*w = [s stringByAppendingString:
    [NSString stringWithCharacters: &euro length: 1]];
  id		all[5];
  int		n;

  all[0] = s;
  all[1] = [[s mutableCopy] autorelease];
  all[2] = w;				// stored as UTF-16
  all[3] = [[w mutableCopy] autorelease];
  all[4] = [[[Plain alloc] initWithString: s] autorelease];
  for (n = 0; n < 5; n++)
    {
      long long	integer = (sizeof(NSInteger) == sizeof(long long)) ? l : i;

      if ([all[n] intValue] != i || [all[n] longLongValue] != l
	|| [all[n] integerValue] != integer)
	{
	  NSLog(@"%@ (%d) gives %d %lld %lld", s, n, [all[n] intValue],
	    (long long)[all[n] integerValue], [all[n] longLongValue]);
	  return NO;
	}
    }
  return YES;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

  PASS(gives(@"2147483647", INT_MAX, 2147483647LL)
    && gives(@"-2147483648", INT_MIN, -2147483648LL),
    "the limits of int")
  PASS(gives(@"2147483648", INT_MAX, 2147483648LL)
    && gives(@"4294967295", INT_MAX, 4294967295LL)
    && gives(@"-2147483649", INT_MIN, -2147483649LL),
    "values out of the range of int")
  PASS(gives(@"9223372036854775807", INT_MAX, LLONG_MAX)
    && gives(@"-9223372036854775808", INT_MIN, LLONG_MIN),
    "the limits of long long")
  PASS(gives(@"9223372036854775808", INT_MAX, LLONG_MAX)
    && gives(@"18446744073709551615", INT_MAX, LLONG_MAX)
    && gives(@"18446744073709551617", INT_MAX, LLONG_MAX)
    && gives(@"-9223372036854775809", INT_MIN, LLONG_MIN),
    "values out of the range of long long")
  PASS(gives(@"+10000000000000000000000", INT_MAX, LLONG_MAX)
    && gives(@"-10000000000000000000000", INT_MIN, LLONG_MIN),
    "numbers of more than 20 characters")
  PASS(gives(@"00000000000000000000000042", 42, 42)
    && gives(@"-0000000000000000000000042", -42, -42),
    "leading zeros")
  PASS(gives(@"", 0, 0) && gives(@"-", 0, 0) && gives(@"+-1", 0, 0)
    && gives(@"abc", 0, 0) && gives(@" \t\n+12x", 12, 12)
    && gives(@"- 1", 0, 0), "other strings")

  [arp release];
  return 0;
}
