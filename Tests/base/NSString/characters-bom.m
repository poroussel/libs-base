/*
 * Strings made from characters dropped a byte order mark at their start,
 * and swapped the bytes of the others after U+FFFE, as is right for encoded
 * data only.  Found by comparing the classes of NSString
 * (Fuzzing/fuzz_string.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

static BOOL
has(NSString *s, const unichar *u, unsigned n)
{
  unichar	buf[8];

  if ([s length] != n)
    {
      return NO;
    }
  [s getCharacters: buf range: NSMakeRange(0, n)];
  return memcmp(buf, u, n * sizeof(unichar)) == 0 ? YES : NO;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  unichar		first[] = { 0xfeff, 0xfffe };
  Class			classes[2];
  unsigned		i, j;

  classes[0] = [NSString class];
  classes[1] = [NSMutableString class];
  for (i = 0; i < 2; i++)
    {
      unichar	u[] = { 'x', first[i], 'b', 'c' };
      NSString	*s;

      for (j = 0; j < 2; j++)
	{
	  Class		c = classes[j];
	  const char	*n = class_getName(c);
	  unichar	*copy;

	  PASS(has([c stringWithCharacters: u + 1 length: 3], u + 1, 3),
	    "%s keeps U+%X at the start of characters", n, first[i])
	  PASS(has([c stringWithCharacters: u + 1 length: 1], u + 1, 1),
	    "%s keeps U+%X alone", n, first[i])
	  copy = malloc(6);
	  memcpy(copy, u + 1, 6);
	  s = [[c alloc] initWithCharactersNoCopy: copy
					   length: 3
				     freeWhenDone: YES];
	  PASS(has(s, u + 1, 3),
	    "%s keeps U+%X at the start of its buffer", n, first[i])
	  [s release];
	}
      s = [NSString stringWithCharacters: u length: 4];
      PASS(has([s substringFromIndex: 1], u + 1, 3),
	"a substring keeps U+%X at its start", first[i])
      PASS(has([[[s substringFromIndex: 1] mutableCopy] autorelease], u + 1, 3),
	"so does a mutable copy of it")
      PASS_EQUAL([@"x" stringByAppendingString: [s substringFromIndex: 1]], s,
	"so that its parts can be put together")
    }

  {
    unichar	bom[] = { 0xfeff, 'b' };
    unichar	swapped[] = { 0xfffe, 0x6200 };
    NSString	*s;

    s = [[[NSString alloc] initWithBytes: bom
				  length: 4
				encoding: NSUnicodeStringEncoding] autorelease];
    PASS_EQUAL(s, @"b", "a byte order mark is removed from encoded data")
    s = [[[NSString alloc] initWithBytes: swapped
				  length: 4
				encoding: NSUnicodeStringEncoding] autorelease];
    PASS_EQUAL(s, @"b", "and the other byte order is handled")
  }
  PASS_EQUAL([NSString stringWithCharacters: 0 length: 0], @"",
    "no characters give an empty string")

  [arp release];
  return 0;
}
