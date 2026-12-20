/* Helpers to test the streams of a network connection: a listener of the
 * test itself, in the same thread, and a delegate which counts events. */
#import <Foundation/Foundation.h>
#import <GNUstepBase/NSStream+GNUstepBase.h>
#import <GNUstepBase/GSTLS.h>
#import "Testing.h"
#import "../../../Headers/GNUstepBase/config.h"
#if	!defined(_WIN32)
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

@interface	Counter : NSObject
{
@public
  NSInputStream		*ip;
  NSOutputStream	*op;
  unsigned		opened[2];	/* Input, output.	*/
  unsigned		bytes[2];
  unsigned		space[2];
  unsigned		ended[2];
  unsigned		failed[2];
  BOOL			reads;		/* Read what arrives.	*/
  NSInteger		last;		/* Result of last read. */
}
- (void) event: (NSStreamEvent)e on: (NSStream*)s;
@end

@implementation	Counter
- (void) dealloc
{
  [ip close];
  [op close];
  RELEASE(ip);
  RELEASE(op);
  [super dealloc];
}
/* For subclasses. */
- (void) event: (NSStreamEvent)e on: (NSStream*)s
{
}
- (void) stream: (NSStream*)s handleEvent: (NSStreamEvent)e
{
  int	i = (s == op) ? 1 : 0;

  switch (e)
    {
      case NSStreamEventOpenCompleted: opened[i]++; break;
      case NSStreamEventHasBytesAvailable:
	bytes[i]++;
	if (reads)
	  {
	    uint8_t	buf[100];

	    last = [ip read: buf maxLength: sizeof(buf)];
	  }
	break;
      case NSStreamEventHasSpaceAvailable: space[i]++; break;
      case NSStreamEventEndEncountered: ended[i]++; break;
      case NSStreamEventErrorOccurred: failed[i]++; break;
      default: break;
    }
  [self event: e on: s];
}
- (void) schedule
{
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];

  [ip scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
  [op scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
}
- (void) connect: (int)port
{
  [NSStream getStreamsToHost: nil port: port inputStream: &ip
    outputStream: &op];
  RETAIN(ip);
  RETAIN(op);
  [ip setDelegate: self];
  [op setDelegate: self];
}
- (void) set: (id)value for: (NSString*)key
{
  [ip setProperty: value forKey: key];
  [op setProperty: value forKey: key];
}
@end

/* Listens on a free port of the loopback interface. */
static inline int
listenOn(int *port)
{
  struct sockaddr_in	a;
  socklen_t		len = sizeof(a);
  int			fd = socket(AF_INET, SOCK_STREAM, 0);

  memset(&a, 0, sizeof(a));
  a.sin_family = AF_INET;
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (fd < 0 || bind(fd, (struct sockaddr*)&a, len) < 0
    || listen(fd, 5) < 0 || getsockname(fd, (struct sockaddr*)&a, &len) < 0)
    {
      perror("listen");
      exit(1);
    }
  fcntl(fd, F_SETFL, O_NONBLOCK);
  *port = ntohs(a.sin_port);
  return fd;
}

/* A port where nothing listens. */
static inline int
closedPort(void)
{
  int	port;

  close(listenOn(&port));
  return port;
}

/* Runs the loop, until the counter is not zero or at most for some time. */
static inline void
runUntil(unsigned *counter, NSTimeInterval seconds)
{
  NSDate	*limit = [NSDate dateWithTimeIntervalSinceNow: seconds];

  while ((0 == counter || 0 == *counter) && [limit timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
	beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
    }
}

#if	GS_USE_GNUTLS
/* Two pairs of streams connected with TLS: what the server sends first is
 * read by the caller. */
@interface	TLSServer : Counter
{
  GSServerStream	*server;
}
- (id) init;
- (int) port;
@end
@implementation	TLSServer
- (void) dealloc
{
  [server close];
  RELEASE(server);
  [super dealloc];
}
- (id) init
{
  server = RETAIN([GSServerStream serverStreamToAddr: @"127.0.0.1" port: 0]);
  [server setProperty: NSStreamSocketSecurityLevelNegotiatedSSL
	       forKey: NSStreamSocketSecurityLevelKey];
  [server setProperty: @"../GSTLS/test.crt" forKey: GSTLSCertificateFile];
  [server setProperty: @"../GSTLS/test.key" forKey: GSTLSCertificateKeyFile];
  [server setProperty: @"asdf" forKey: GSTLSCertificateKeyPassword];
  [server setDelegate: self];
  [server scheduleInRunLoop: [NSRunLoop currentRunLoop]
		    forMode: NSDefaultRunLoopMode];
  [server open];
  return self;
}
- (int) port
{
  return [[server propertyForKey: GSStreamLocalPortKey] intValue];
}
- (void) stream: (NSStream*)s handleEvent: (NSStreamEvent)e
{
  if (s != (NSStream*)server)
    {
      [super stream: s handleEvent: e];
    }
  else if (NSStreamEventHasBytesAvailable == e && nil == ip)
    {
      [server acceptWithInputStream: &ip outputStream: &op];
      RETAIN(ip);
      RETAIN(op);
      [ip setDelegate: self];
      [op setDelegate: self];
      [self schedule];
      [ip open];
      [op open];
    }
}
@end
#endif	/* GS_USE_GNUTLS */
#endif	/* _WIN32 */
