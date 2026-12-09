/*
 * When NSSerializer uniques strings, a string met again is written as a
 * cross reference: the index of its first occurrence among the strings
 * of the data.  NSDeserializer kept these strings in an array without
 * retaining them, counting on the containers built from the data to
 * keep them alive; but a dictionary given the same key twice releases
 * the first value, and a later cross reference to it then used a freed
 * object.  Found by fuzzing NSDeserializer (Fuzzing/fuzz_serializer.m:
 * heap-use-after-free in -[GSString hash]).
 *
 * The data here is built by hand, as NSSerializer never writes a key
 * twice.  Before the fix the test crashes.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static void
code(NSMutableData *d, unsigned char c)
{
  [d appendBytes: &c length: 1];
}

static void
count(NSMutableData *d, uint32_t n)
{
  n = NSSwapHostIntToBig(n);
  [d appendBytes: &n length: 4];
}

/* An ASCII string (type 1): its length including the nul, then it. */
static void
cstring(NSMutableData *d, const char *s)
{
  code(d, 1);
  count(d, strlen(s) + 1);
  [d appendBytes: s length: strlen(s) + 1];
}

/* A cross reference (type 0) to the n'th string of the data. */
static void
xref(NSMutableData *d, uint32_t n)
{
  code(d, 0);
  count(d, n);
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSMutableData		*d;
  NSDictionary		*dict;
  unsigned		cursor;
  int			way;

  /* Strings are numbered in the order they appear: 0 "k", 1 "first",
   * 2 "k", 3 "second", 4 "x", 5 "y".
   */
  d = [NSMutableData data];
  code(d, 1);			/* strings were uniqued */
  code(d, 5);			/* dictionary */
  count(d, 4);
  cstring(d, "k");
  cstring(d, "first");
  cstring(d, "k");		/* same key: "first" is released */
  cstring(d, "second");
  cstring(d, "x");
  xref(d, 1);			/* "first" */
  cstring(d, "y");
  xref(d, 2);			/* the second "k" key */

  for (way = 0; way < 3; way++)
    {
      NSAutoreleasePool	*inner = [NSAutoreleasePool new];

      cursor = 0;
      if (way == 0)
	dict = [NSDeserializer deserializePropertyListFromData: d
					     mutableContainers: NO];
      else if (way == 1)
	dict = [NSDeserializer deserializePropertyListFromData: d
						      atCursor: &cursor
					     mutableContainers: YES];
      else
	{
	  /* A proxy, which decodes the data when asked for -self. */
	  dict = [NSDeserializer deserializePropertyListLazilyFromData: d
							     atCursor: &cursor
							       length: 0
						    mutableContainers: NO];
	  dict = [dict self];
	}
      PASS([dict isKindOfClass: [NSDictionary class]] && [dict count] == 3,
	"way %d: a dictionary with a key given twice has three entries", way);
      PASS_EQUAL([dict objectForKey: @"k"], @"second",
	"way %d: the second value of the key is kept", way);
      PASS_EQUAL([dict objectForKey: @"x"], @"first",
	"way %d: a cross reference to the replaced value gives it", way);
      PASS_EQUAL([dict objectForKey: @"y"], @"k",
	"way %d: a cross reference to the key given twice gives it", way);
      [inner release];
    }

  [arp release];
  return 0;
}
