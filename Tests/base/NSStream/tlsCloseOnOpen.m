/* A TLS stream closed as soon as it is open must leave the run loop, which
 * does not retain it. */
#import "stream_test.h"

#if	!defined(_WIN32)
@interface	Closer : Counter
@end
@implementation	Closer
- (void) event: (NSStreamEvent)e on: (NSStream*)s
{
  if (NSStreamEventOpenCompleted == e && s == ip)
    {
      [ip close];
      [op close];
    }
}
@end
#endif

int
main()
{
  START_SET("close a TLS stream when it is open")
#if	defined(_WIN32) || !GS_USE_GNUTLS
  SKIP("no TLS support")
#else
  TLSServer	*s = AUTORELEASE([TLSServer new]);
  Counter	*c = AUTORELEASE([Closer new]);
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];
  NSString	*mode = @"ClientMode";
  NSDate	*limit;

  [c connect: [s port]];
  [c set: NSStreamSocketSecurityLevelNegotiatedSSL
     for: NSStreamSocketSecurityLevelKey];
  [c set: @"NO" for: GSTLSVerify];
  [c->ip scheduleInRunLoop: loop forMode: mode];
  [c->op scheduleInRunLoop: loop forMode: mode];
  [c->ip open];
  [c->op open];
  limit = [NSDate dateWithTimeIntervalSinceNow: 10.0];
  while (c->opened[0] == 0 && [limit timeIntervalSinceNow] > 0.0)
    {
      [loop runMode: mode
	 beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
      runUntil(0, 0.02);
    }
  PASS(c->opened[0] == 1, "the stream was opened")
  PASS([loop runMode: mode
	  beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]] == NO,
    "the run loop has nothing left in the mode of the streams closed")
#endif
  END_SET("close a TLS stream when it is open")
  return 0;
}
