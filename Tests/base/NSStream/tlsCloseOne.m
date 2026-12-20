/* When one of the streams is closed during the handshake, there is no TLS
 * session: the other one must not be seen as open. */
#import "stream_test.h"

int
main()
{
  START_SET("close a stream during the handshake")
#if	defined(_WIN32) || !GS_USE_GNUTLS
  SKIP("no TLS support")
#else
  int		port;
  int		l = listenOn(&port);
  int		closed;

  for (closed = 0; closed < 2; closed++)
    {
      Counter	*c = AUTORELEASE([Counter new]);
      NSStream	*other;
      int	peer;

      [c connect: port];
      [c set: NSStreamSocketSecurityLevelNegotiatedSSL
	 for: NSStreamSocketSecurityLevelKey];
      [c schedule];
      [c->ip open];
      [c->op open];
      runUntil(0, 0.2);
      peer = accept(l, 0, 0);
      other = closed ? (NSStream*)c->ip : (NSStream*)c->op;
      [(closed ? (NSStream*)c->op : (NSStream*)c->ip) close];
      (void)write(peer, "clear text", 10);
      runUntil(&c->failed[1 - closed], 2.0);
      PASS(c->failed[1 - closed] == 1, "the %s has an error",
	closed ? "input" : "output")
      PASS(c->opened[1 - closed] == 0
	&& [other streamStatus] == NSStreamStatusError,
	"the %s is never open", closed ? "input" : "output")
      other = closed ? (NSStream*)c->op : (NSStream*)c->ip;
      PASS([other streamStatus] == NSStreamStatusClosed
	&& [other streamError] == nil, "the %s is closed, without an error",
	closed ? "output" : "input")
      close(peer);
    }
  close(l);
#endif
  END_SET("close a stream during the handshake")
  return 0;
}
