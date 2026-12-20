/* The status of a stream which failed or was closed must not change: it is
 * used to schedule it, and to know when to close the descriptor. */
#import "stream_test.h"

int
main()
{
  START_SET("final status")
#if	defined(_WIN32)
  SKIP("uses BSD sockets")
#else
  Counter	*c = AUTORELEASE([Counter new]);
  uint8_t	buf[10];
  int		before;

  [c connect: closedPort()];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&c->failed[0], 5.0);
  PASS([c->ip streamStatus] == NSStreamStatusError, "the connection fails")
  PASS([c->ip read: buf maxLength: 10] == -1, "then it can not be read")
  PASS([c->ip streamStatus] == NSStreamStatusError
    && [c->ip streamError] != nil, "and the stream still has an error")
  PASS([c->op write: buf maxLength: 10] == -1
    && [c->op streamStatus] == NSStreamStatusError, "the same when writing")

  before = dup(0);
  close(before);
  c = AUTORELEASE([Counter new]);
  [c connect: closedPort()];
  [c schedule];
  [c->op open];
  [c->ip open];
  [c->ip close];
  runUntil(&c->failed[1], 5.0);
  PASS([c->op streamStatus] == NSStreamStatusError, "the output fails")
  PASS([c->ip streamStatus] == NSStreamStatusClosed,
    "the input closed before is still closed")
  [c->op close];
  PASS(fcntl(before, F_GETFD) < 0, "the descriptor is closed")
#endif
  END_SET("final status")
  return 0;
}
