/*
 * An integer above LLONG_MAX in an XML property list was read as LLONG_MAX:
 * the parser counted on -longLongValue wrapping it, which the classes
 * strings really have do not.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"
#include <limits.h>

static id
parse(NSString *value)
{
  NSString	*s;

  s = [NSString stringWithFormat: @"<?xml version=\"1.0\"?>"
    @"<plist version=\"1.0\"><array><integer>%@</integer></array></plist>",
    value];
  return [[NSPropertyListSerialization
    propertyListWithData: [s dataUsingEncoding: NSUTF8StringEncoding]
		 options: 0
		  format: 0
		   error: 0] lastObject];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSNumber		*n;
  NSData		*d;

  PASS([parse(@"18446744073709551615") unsignedLongLongValue] == ULLONG_MAX,
    "the largest unsigned integer can be read")
  PASS([parse(@"9223372036854775808") unsignedLongLongValue]
    == 9223372036854775808ULL, "and the first one above LLONG_MAX")
  PASS([parse(@"-9223372036854775808") longLongValue] == LLONG_MIN
    && [parse(@"9223372036854775807") longLongValue] == LLONG_MAX
    && [parse(@" 42 ") intValue] == 42 && [parse(@"-1") intValue] == -1,
    "as can signed ones")

  n = [NSNumber numberWithUnsignedLongLong: ULLONG_MAX - 1];
  d = [NSPropertyListSerialization
    dataWithPropertyList: [NSArray arrayWithObject: n]
		  format: NSPropertyListXMLFormat_v1_0
		 options: 0
		   error: 0];
  PASS_EQUAL([[NSPropertyListSerialization propertyListWithData: d
							options: 0
							 format: 0
							  error: 0]
    lastObject], n, "such a number survives being written and read")

  [arp release];
  return 0;
}
