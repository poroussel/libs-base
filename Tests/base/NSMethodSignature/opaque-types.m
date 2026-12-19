/* A structure or union may be known by its name only: the name is not the
 * types of its members.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSMethodSignature	*sig;
  const char		*types[] = {
    "v@:{Thing}i", "v@:(Thing)i", "v@:{cc}i", "v@:(dd)i",
    "v@:{Thing=}i", "v@:(Thing=)i", 0
  };
  unsigned		i;

  START_SET("opaque types")

  for (i = 0; types[i] != 0; i++)
    {
      sig = nil;
      NS_DURING
	sig = [NSMethodSignature signatureWithObjCTypes: types[i]];
	PASS([sig numberOfArguments] == 4
	  && strcmp([sig getArgumentTypeAtIndex: 3], @encode(int)) == 0,
	  "the arguments of '%s' are right", types[i])
      NS_HANDLER
	PASS(NO, "'%s' is accepted", types[i])
      NS_ENDHANDLER
    }

  END_SET("opaque types")

  [arp release];
  return 0;
}
