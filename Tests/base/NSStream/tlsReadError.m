/* An error of TLS when reading must be reported. */
#import "stream_test.h"

@interface	NSStream (Private)
- (void*) _loopID;
@end

int
main()
{
  START_SET("TLS read error")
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
  runUntil(&c->opened[0], 10.0);
  /* A record which was not made by the server. */
  if (write((int)(intptr_t)[s->op _loopID],
    "\x17\x03\x03\x00\x20" "0123456789abcdef0123456789abcdef", 37) != 37)
    {
      perror("write");
    }
  runUntil(&c->failed[0], 2.0);
  PASS(c->last == -1, "the read fails")
  PASS(c->failed[0] == 1, "the error is reported")
  PASS([c->ip streamStatus] == NSStreamStatusError
    && [[[c->ip streamError] localizedDescription] length] > 0,
    "the stream has an error")
  count = c->bytes[0];
  runUntil(0, 0.2);
  PASS(c->bytes[0] == count, "nothing more is reported")
#endif
  END_SET("TLS read error")
  return 0;
}
