/* The end of a TLS session must be reported, once. */
#import "stream_test.h"

#if	!defined(_WIN32)
@interface	NSStream (Private)
- (void*) _loopID;
@end

/* Closes its stream when told of the end. */
@interface	Closer : Counter
@end
@implementation	Closer
- (void) event: (NSStreamEvent)e on: (NSStream*)s
{
  if (NSStreamEventEndEncountered == e) [s close];
}
@end
#endif

int
main()
{
  START_SET("end of a TLS session")
#if	defined(_WIN32) || !GS_USE_GNUTLS
  SKIP("no TLS support")
#else
  TLSServer	*s = AUTORELEASE([TLSServer new]);
  Counter	*c = AUTORELEASE([Counter new]);
  unsigned	count;

  c->reads = YES;
  [c connect: [s port]];
  [c set: NSStreamSocketSecurityLevelNegotiatedSSL
     for: NSStreamSocketSecurityLevelKey];
  [c set: @"NO" for: GSTLSVerify];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&s->space[1], 10.0);
  [s->op write: (const uint8_t*)"hello" maxLength: 5];
  runUntil(&c->bytes[0], 10.0);
  PASS(c->last == 5, "data is received")
  [s->op close];
  [s->ip close];
  runUntil(&c->ended[0], 2.0);
  PASS(c->ended[0] == 1, "the end is reported")
  PASS([c->ip streamStatus] == NSStreamStatusAtEnd, "the status is at end")
  count = c->bytes[0];
  runUntil(0, 0.2);
  PASS(c->bytes[0] == count, "nothing more is reported")

  /* Many servers close the connection without ending the TLS session. */
  s = AUTORELEASE([TLSServer new]);
  c = AUTORELEASE([Closer new]);
  c->reads = YES;
  [c connect: [s port]];
  [c set: NSStreamSocketSecurityLevelNegotiatedSSL
     for: NSStreamSocketSecurityLevelKey];
  [c set: @"NO" for: GSTLSVerify];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&s->space[1], 10.0);
  runUntil(&c->opened[0], 10.0);
  shutdown((int)(intptr_t)[s->op _loopID], SHUT_RDWR);
  runUntil(&c->ended[0], 2.0);
  PASS(c->ended[0] == 1, "the end of the connection is reported too")
  PASS([c->ip streamStatus] == NSStreamStatusClosed
    && [c->ip streamError] == nil, "a stream closed then has no error")
#endif
  END_SET("end of a TLS session")
  return 0;
}
