/* The two streams of a connection have the same descriptor, but each must
 * receive its own events from the run loop. */
#import "stream_test.h"

int
main()
{
  START_SET("same descriptor")
#if	defined(_WIN32)
  SKIP("uses BSD sockets")
#else
  Counter	*c = AUTORELEASE([Counter new]);

  [NSStream getLocalStreamsToPath: @"/nonexistent/socket"
		      inputStream: &c->ip
		     outputStream: &c->op];
  RETAIN(c->ip);
  RETAIN(c->op);
  [c->ip setDelegate: c];
  [c->op setDelegate: c];
  [c->ip open];
  [c->op open];
  PASS([c->ip streamStatus] == NSStreamStatusError
    && [c->op streamStatus] == NSStreamStatusError, "both streams fail")
  [c schedule];
  runUntil(&c->failed[0], 1.0);
  runUntil(&c->failed[1], 1.0);
  PASS(c->failed[0] == 1, "the input reports the error")
  PASS(c->failed[1] == 1, "the output reports the error")
#endif
  END_SET("same descriptor")
  return 0;
}
