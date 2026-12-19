/*
 * -intValue and others gave characters beyond U+00FF of a string stored as
 * UTF-16 to isspace() and isdigit(), which then read outside of their table:
 * some characters were taken for digits.  Found by comparing the classes of
 * NSString (Fuzzing/fuzz_string.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  unsigned		c;
  unsigned		bad = 0;

  for (c = 0x100; c < 0xd800; c++)
    {
      unichar	digit[] = { '-', c, '2' };
      unichar	space[] = { c, '4', '2' };
      NSString	*d = [[NSString alloc] initWithCharacters: digit length: 3];
      NSString	*s = [[NSString alloc] initWithCharacters: space length: 3];

      if ([d intValue] != 0 || [d integerValue] != 0 || [d longLongValue] != 0
	|| [s intValue] != 0 || [[[s mutableCopy] autorelease] intValue] != 0)
	{
	  bad++;
	}
      [d release];
      [s release];
    }
  PASS(bad == 0, "no character beyond U+00FF is a digit or a space")
  {
    unichar	u[] = { ' ', '-', '4', '2', 0x8734 };

    PASS([[NSString stringWithCharacters: u length: 5] intValue] == -42,
      "a number is read up to such a character")
  }

  [arp release];
  return 0;
}
