/*
 * ICU does not terminate a result which exactly fills the buffer, so that
 * reading it as a C string went past the end.  The test needs a library
 * built with AddressSanitizer to fail reliably.  Found by fuzzing
 * (Fuzzing/fuzz_types.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

#if	defined(GS_USE_ICU)
#define	NSLOCALE_SUPPORTED	GS_USE_ICU
#else
#define	NSLOCALE_SUPPORTED	1 /* Assume Apple support */
#endif

int main()
{
  START_SET("NSLocale long identifiers")
  NSUInteger	n;
  BOOL		ok = YES;

  if (!NSLOCALE_SUPPORTED)
    SKIP("NSLocale not supported\nThe ICU library was not available when GNUstep-base was built")

  for (n = 80; n < 200; n++)
    {
      NSString	*value;
      NSString	*found;
      NSLocale	*locale;

      value = [@"" stringByPaddingToLength: n
				withString: @"a"
			   startingAtIndex: 0];
      value = [@"en_US@calendar=" stringByAppendingString: value];
      found = [[NSLocale componentsFromLocaleIdentifier: value]
	objectForKey: NSLocaleCalendarIdentifier];
      if (found != nil && [found length] != n)
	{
	  ok = NO;
	}
      locale = [[NSLocale alloc] initWithLocaleIdentifier: value];
      if (locale != nil && [[locale localeIdentifier] length] > [value length])
	{
	  ok = NO;
	}
      [locale release];
    }
  PASS(ok, "long identifiers are not read past their end")

  END_SET("NSLocale long identifiers")
  return 0;
}
