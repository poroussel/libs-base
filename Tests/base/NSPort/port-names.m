/*
 * NSSocketPort and NSMessagePort read the first item a peer sends on a
 * connection as the name of its port: a TCP port number and a host
 * address, or a version byte and a socket path.  The name was passed
 * to strncmp() and +stringWithUTF8String: without checking that it was
 * nul terminated within the item, so they read past the item, and past
 * the end of the 8192 byte read buffer when the data filled it.  Found
 * while reviewing the code fuzzed by Fuzzing/fuzz_socketport.m.
 *
 * The read past the buffer only shows with an AddressSanitizer build;
 * a name ended by the next item's header (whose first byte is 0) shows
 * in any build: it was accepted.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

#if	!defined(_WIN32)
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <errno.h>
#include <unistd.h>

@interface NSMessagePort (MalformedTest)
- (const unsigned char *) _name;
@end

@interface	Receiver : NSObject
{
@public
  NSMutableArray	*messages;
}
@end
@implementation	Receiver
- (id) init
{
  messages = [NSMutableArray new];
  return self;
}
- (void) handlePortMessage: (NSPortMessage*)m
{
  [messages addObject: [m components]];
}
@end

static NSString	*escaped = nil;

static void
item(NSMutableData *m, uint32_t type, const void *bytes, uint32_t length)
{
  uint32_t	h[2];

  h[0] = NSSwapHostIntToBig(type);
  h[1] = NSSwapHostIntToBig(length);
  [m appendBytes: h length: sizeof(h)];
  if (bytes != 0)
    [m appendBytes: bytes length: length];
}

/* A message header item: the message id and number of items, then the
 * first data item's bytes.
 */
static void
header(NSMutableData *m, uint32_t nItems, NSData *first)
{
  NSMutableData	*h = [NSMutableData data];
  uint32_t	v[2];

  v[0] = NSSwapHostIntToBig(42);
  v[1] = NSSwapHostIntToBig(nItems);
  [h appendBytes: v length: sizeof(v)];
  [h appendData: first];
  item(m, 3, [h bytes], [h length]);
}

/* Connects to the port, sends the data, closes the sending side and
 * runs the run loop until the port closes the connection.  Returns NO
 * if an exception left the run loop (its name is in 'escaped') or the
 * port did not close the connection.
 */
static BOOL
deliver(NSPort *port, BOOL isSocket, NSData *data)
{
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];
  const char	*bytes = [data bytes];
  NSUInteger	len = [data length];
  NSUInteger	off = 0;
  BOOL		shut = NO;
  BOOL		closed = NO;
  int		passes;
  int		fd;

  DESTROY(escaped);
  if (isSocket)
    {
      struct sockaddr_in	sin;

      fd = socket(AF_INET, SOCK_STREAM, 0);
      memset(&sin, 0, sizeof(sin));
      sin.sin_family = AF_INET;
      sin.sin_port = htons([(NSSocketPort*)port portNumber]);
      sin.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
      if (connect(fd, (struct sockaddr*)&sin, sizeof(sin)) < 0)
	return NO;
    }
  else
    {
      struct sockaddr_un	sun;

      fd = socket(AF_UNIX, SOCK_STREAM, 0);
      memset(&sun, 0, sizeof(sun));
      sun.sun_family = AF_UNIX;
      strncpy(sun.sun_path, (const char*)[(NSMessagePort*)port _name],
	sizeof(sun.sun_path) - 1);
      if (connect(fd, (struct sockaddr*)&sun, sizeof(sun)) < 0)
	return NO;
    }

  for (passes = 0; passes < 500 && closed == NO; passes++)
    {
      if (off < len)
	{
	  ssize_t	n = send(fd, bytes + off, len - off,
	    MSG_DONTWAIT | MSG_NOSIGNAL);

	  if (n > 0)
	    off += n;
	  else if (n < 0 && errno != EAGAIN && errno != EINTR)
	    closed = YES;
	}
      if (off == len && shut == NO)
	{
	  shutdown(fd, SHUT_WR);
	  shut = YES;
	}
      NS_DURING
	{
	  [loop runMode: NSDefaultRunLoopMode
	     beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.01]];
	}
      NS_HANDLER
	{
	  ASSIGN(escaped, [localException name]);
	}
      NS_ENDHANDLER
      if (escaped != nil)
	break;
      if (closed == NO)
	{
	  char		b[64];
	  ssize_t	n;

	  while ((n = recv(fd, b, sizeof(b), MSG_DONTWAIT)) > 0)
	    ;
	  if (n == 0 || (errno != EAGAIN && errno != EINTR))
	    closed = YES;
	}
    }
  close(fd);
  return (escaped == nil && closed == YES) ? YES : NO;
}

static void
test(NSPort *port, BOOL isSocket, Receiver *r)
{
  NSString		*kind = isSocket ? @"NSSocketPort" : @"NSMessagePort";
  const char		*name = isSocket ? "127.0.0.1" : "/tmp/nonexistent-port";
  NSUInteger		nl = strlen(name);
  NSMutableData		*p;
  NSMutableData		*m;
  NSMutableData		*fill;

  /* The port name item, with or without the terminating nul. */
  p = [NSMutableData data];
  if (isSocket)
    {
      uint16_t	n = NSSwapHostShortToBig(4321);

      [p appendBytes: &n length: 2];
    }
  else
    {
      [p appendBytes: "" length: 1];
    }
  [p appendBytes: name length: nl + 1];

  m = [NSMutableData data];
  item(m, 1, [p bytes], [p length]);
  header(m, 1, [NSData dataWithBytes: "abc" length: 3]);
  [r->messages removeAllObjects];
  PASS(deliver(port, isSocket, m) && [r->messages count] == 1,
    "%s: a message after a correct port name is delivered",
    [kind UTF8String]);

  m = [NSMutableData data];
  item(m, 1, [p bytes], [p length] - 1);
  header(m, 1, [NSData dataWithBytes: "abc" length: 3]);
  [r->messages removeAllObjects];
  PASS(deliver(port, isSocket, m) && [r->messages count] == 0,
    "%s: a port name not nul terminated in its item is rejected",
    [kind UTF8String]);

  /* A name of the largest length accepted, without a nul, followed by
   * enough data to fill the read buffer.
   */
  m = [NSMutableData data];
  fill = [NSMutableData dataWithLength: isSocket ? 128 : 512];
  memset([fill mutableBytes], 'a', [fill length]);
  item(m, 1, [fill bytes], [fill length]);
  [fill setLength: 9000];
  memset([fill mutableBytes], 'a', [fill length]);
  [m appendData: fill];
  [r->messages removeAllObjects];
  PASS(deliver(port, isSocket, m) && [r->messages count] == 0,
    "%s: a port name filling the read buffer is rejected",
    [kind UTF8String]);
}
#endif

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

#if	defined(_WIN32)
  testHopeful = YES;
#else
  NSSocketPort	*sp;
  NSMessagePort	*mp;
  Receiver	*r = [[Receiver new] autorelease];

  sp = [NSSocketPort portWithNumber: 0
			     onHost: nil
		       forceAddress: @"127.0.0.1"
			   listener: YES];
  [sp setDelegate: r];
  [[NSRunLoop currentRunLoop] addPort: sp forMode: NSDefaultRunLoopMode];
  test(sp, YES, r);
  [[NSRunLoop currentRunLoop] removePort: sp forMode: NSDefaultRunLoopMode];
  [sp invalidate];

  mp = (NSMessagePort*)[NSMessagePort port];
  [mp setDelegate: r];
  [[NSRunLoop currentRunLoop] addPort: mp forMode: NSDefaultRunLoopMode];
  test(mp, NO, r);
  [[NSRunLoop currentRunLoop] removePort: mp forMode: NSDefaultRunLoopMode];
  [mp invalidate];
#endif

  [arp release];
  return 0;
}
