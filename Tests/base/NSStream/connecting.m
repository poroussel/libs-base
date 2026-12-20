/* What is done with one of the streams while they are connecting must not
 * prevent the other from being opened. */
#import "stream_test.h"

#if	!defined(_WIN32)
static Counter *
start(int port, BOOL inputFirst)
{
  Counter	*c = AUTORELEASE([Counter new]);

  [c connect: port];
  [c schedule];
  if (inputFirst)
    {
      [c->ip open];
      [c->op open];
    }
  else
    {
      [c->op open];
      [c->ip open];
    }
  return c;
}

@interface	Closer : Counter
@end
@implementation	Closer
- (void) event: (NSStreamEvent)e on: (NSStream*)s
{
  if (NSStreamEventOpenCompleted == e && s == op) [op close];
}
@end
#endif

int
main()
{
  START_SET("connecting")
#if	defined(_WIN32)
  SKIP("uses BSD sockets")
#else
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];
  int		port;
  int		l = listenOn(&port);
  Counter	*c;
  uint8_t	buf[10];

  c = start(port, YES);
  if ([c->ip streamStatus] != NSStreamStatusOpening)
    {
      SKIP("connects at once")
    }
  PASS([c->ip read: buf maxLength: 10] == -1
    && [c->ip streamStatus] == NSStreamStatusOpening,
    "reading too early changes nothing")
  PASS([c->op write: buf maxLength: 10] <= 0
    && [c->op streamStatus] == NSStreamStatusOpening,
    "writing too early changes nothing")
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1 && c->opened[1] == 1, "both streams are opened")

  c = start(port, YES);
  [c->ip close];
  runUntil(&c->opened[1], 2.0);
  PASS(c->opened[1] == 1 && [c->op streamStatus] == NSStreamStatusOpen,
    "the output is opened when the input was closed")
  c = start(port, YES);
  [c->op close];
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1 && [c->ip streamStatus] == NSStreamStatusOpen,
    "the input is opened when the output was closed")

  c = start(port, YES);
  [c->ip removeFromRunLoop: loop forMode: NSDefaultRunLoopMode];
  [c->ip scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1 && c->opened[1] == 1,
    "both are opened when one was removed from the run loop and added again")

  c = start(port, YES);
  [c->ip open];
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1 && c->opened[1] == 1,
    "opening a stream again changes nothing")

  c = AUTORELEASE([Closer new]);
  [c connect: port];
  [c schedule];
  [c->op open];
  [c->ip open];
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1 && [c->ip streamStatus] == NSStreamStatusOpen,
    "the input is opened when the output is closed as soon as it is open")
  close(l);
#endif
  END_SET("connecting")
  return 0;
}
