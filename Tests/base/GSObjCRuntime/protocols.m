/*
 * GSProtocolFromName() keeps a cache of protocols by name, to which
 * GSRegisterProtocol() and lookups of new names add.  Growing the cache
 * frees its old bucket array, so lookups must not read it while another
 * thread adds to it.  Check that lookups give the right protocols while
 * other threads keep adding.  (Before the fix, lookups read the cache
 * without the lock: that is only seen reliably with an AddressSanitizer
 * or ThreadSanitizer build of the library.)
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSObjCRuntime.h>
#import "Testing.h"

#define	THREADS		4
#define	PROTOCOLS	2000

static Protocol		*copying;
static Protocol		*coding;
static NSConditionLock	*done;
static NSLock		*errorLock;
static unsigned		errors;
static unsigned		lookups;

@interface Worker : NSObject
+ (void) run: (NSNumber*)index;
@end

@implementation Worker
+ (void) run: (NSNumber*)index
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  unsigned		bad = 0;
  unsigned		count = 0;
  int			i;

  for (i = 0; i < PROTOCOLS; i++)
    {
      char	name[64];
      Protocol	*p;

      snprintf(name, sizeof(name), "GSObjCRuntimeTest_%d_%d",
	[index intValue], i);
#if defined(__GNUSTEP_RUNTIME__)
      p = objc_allocateProtocol(name);
      objc_registerProtocol(p);
      if (i % 2 == 0)
	{
	  GSRegisterProtocol(p);	// added to the cache directly
	}
      if (GSProtocolFromName(name) != p)	// or added by the lookup
	{
	  bad++;
	}
      count++;
#endif
      if (GSProtocolFromName("NSCopying") != copying
	|| GSProtocolFromName("NSCoding") != coding
	|| GSProtocolFromName("GSObjCRuntimeTestNoSuchProtocol") != nil)
	{
	  bad++;
	}
      count += 3;
    }
  [errorLock lock];
  errors += bad;
  lookups += count;
  [errorLock unlock];
  [done lock];
  [done unlockWithCondition: [done condition] + 1];
  [arp release];
}
@end

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  int			i;

  copying = objc_getProtocol("NSCopying");
  coding = objc_getProtocol("NSCoding");

  START_SET("lookups")

  PASS(copying != nil && GSProtocolFromName("NSCopying") == copying,
    "a protocol is found by name")
  PASS(GSProtocolFromName("NSCopying") == copying,
    "it is found again (from the cache)")
  PASS(NSProtocolFromString(@"NSCoding") == coding,
    "NSProtocolFromString() finds a protocol")
  PASS(GSProtocolFromName("GSObjCRuntimeTestNoSuchProtocol") == nil,
    "an unknown name gives nil")
  PASS(GSProtocolFromName(NULL) == nil, "a NULL name gives nil")

  END_SET("lookups")

  START_SET("concurrent lookups")

  done = [[NSConditionLock alloc] initWithCondition: 0];
  errorLock = [NSLock new];
  for (i = 0; i < THREADS; i++)
    {
      [NSThread detachNewThreadSelector: @selector(run:)
			       toTarget: [Worker class]
			     withObject: [NSNumber numberWithInt: i]];
    }
  PASS([done lockWhenCondition: THREADS
		    beforeDate: [NSDate dateWithTimeIntervalSinceNow: 120]],
    "all threads finish")
  [done unlock];
  PASS(errors == 0 && lookups >= THREADS * PROTOCOLS * 3,
    "every concurrent lookup gives the right protocol (%u errors)", errors)

  END_SET("concurrent lookups")

  [arp release];
  return 0;
}
