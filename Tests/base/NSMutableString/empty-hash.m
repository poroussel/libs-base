/* The hash of a mutable string is cached, so -setString: must discard it
 * even if the new string is empty.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSMutableString	*s;

  START_SET("hash of an emptied string")

  s = [NSMutableString stringWithString: @"not empty"];
  [s hash];
  [s setString: @""];
  PASS([s isEqual: @""] && [s hash] == [@"" hash],
    "an 8-bit string emptied with an empty string has its hash")

  s = [NSMutableString stringWithFormat: @"%C", (unichar)0x20ac];
  [s hash];
  [s setString: [NSMutableString string]];
  PASS([s isEqual: @""] && [s hash] == [@"" hash],
    "a UTF-16 string emptied with an empty string has its hash")

  END_SET("hash of an emptied string")

  [arp release];
  return 0;
}
