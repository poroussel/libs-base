/*
 * A literal, case insensitive comparison of a string stored as 8-bit data
 * with one stored as UTF-16 did not match accented letters, as it used the
 * tolower() of the C library for the former.  Found by comparing the
 * classes of NSString (Fuzzing/fuzz_string.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

@interface NSString (RegressionTesting)
- (NSString*) _unicodeString;
@end

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSUInteger		mask = NSLiteralSearch | NSCaseInsensitiveSearch;
  unichar		u[] = { 'a', 0xc9 };
  unichar		l[] = { 'A', 0xe9 };
  unichar		o[] = { 'a', 0xea };
  NSString		*upper = [NSString stringWithCharacters: u length: 2];
  NSString		*lower = [NSString stringWithCharacters: l length: 2];
  NSString		*other = [NSString stringWithCharacters: o length: 2];

  PASS([upper compare: lower options: mask] == NSOrderedSame,
    "both 8-bit")
  PASS([upper compare: [upper _unicodeString] options: mask]
    == NSOrderedSame, "8-bit and UTF-16, same case")
  PASS([upper compare: [lower _unicodeString] options: mask]
    == NSOrderedSame, "8-bit and UTF-16")
  PASS([[upper _unicodeString] compare: lower options: mask]
    == NSOrderedSame, "UTF-16 and 8-bit")
  PASS([upper compare: [other _unicodeString] options: mask]
    == NSOrderedAscending, "different letters, 8-bit and UTF-16")
  PASS([[other _unicodeString] compare: upper options: mask]
    == NSOrderedDescending, "different letters, UTF-16 and 8-bit")

  [arp release];
  return 0;
}
