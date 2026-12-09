/*
 * NSSocketPort and NSMessagePort read what a peer sends on a connection
 * as items (a type and a length) making up port messages (a header
 * giving the number of items, then the items).  The peer may send
 * anything: a message header announcing no items made an NSAssert()
 * fail, and the exception left the run loop (in a server, -[NSRunLoop
 * run]); an announced number of items or item length was used to
 * allocate memory before the data arrived (up to 32GB from 16 bytes),
 * which also raised out of the run loop when the allocation failed.
 * Found by fuzzing both ports (Fuzzing/fuzz_socketport.m and
 * fuzz_messageport.m).
 *
 * The address space is limited to 3GB (except under AddressSanitizer,
 * which needs far more), so that the allocations of the announced sizes
 * fail as they would on a smaller machine.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

#if	!defined(_WIN32)
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/resource.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <errno.h>
#include <unistd.h>

#if	defined(__has_feature)
#  if	__has_feature(address_sanitizer)
#    define	UNDER_ASAN	1
#  endif
#endif
#if	defined(__SANITIZE_ADDRESS__)
#  define	UNDER_ASAN	1
#endif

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
  NSMutableData		*first = [NSMutableData data];
  NSMutableData		*m;
  NSMutableData		*big;
  NSArray		*c;

  /* The item telling the port who connects. */
  if (isSocket)
    {
      uint16_t	n = NSSwapHostShortToBig(4321);

      [first appendBytes: &n length: 2];
      [first appendBytes: "127.0.0.1" length: 10];
    }
  else
    {
      [first appendBytes: "\0/tmp/nonexistent-port" length: 23];
    }
  m = [NSMutableData data];
  item(m, 1, [first bytes], [first length]);
  first = m;

  /* A message which is correct: header with data, empty data, data
   * larger than the read buffer (8192 bytes).
   */
  big = [NSMutableData dataWithLength: 100000];
  memset([big mutableBytes], 'x', 100000);
  m = [[first mutableCopy] autorelease];
  header(m, 3, [NSData dataWithBytes: "abc" length: 3]);
  item(m, 2, 0, 0);
  item(m, 2, [big bytes], [big length]);
  [r->messages removeAllObjects];
  PASS(deliver(port, isSocket, m),
    "%s: a correct message is read", [kind UTF8String]);
  c = [r->messages lastObject];
  PASS([r->messages count] == 1 && [c count] == 3
    && [[c objectAtIndex: 0] isEqual: [NSData dataWithBytes: "abc" length: 3]]
    && [[c objectAtIndex: 1] length] == 0
    && [[c objectAtIndex: 2] isEqual: big],
    "%s: it is delivered with its three items", [kind UTF8String]);

  m = [[first mutableCopy] autorelease];
  header(m, 0xfffffff0, [NSData dataWithBytes: "abc" length: 3]);
  PASS(deliver(port, isSocket, m),
    "%s: a huge number of items is not allocated for", [kind UTF8String]);

  m = [[first mutableCopy] autorelease];
  header(m, 2, [NSData dataWithBytes: "abc" length: 3]);
  item(m, 2, 0, 0xfffffff0);
  [m appendBytes: "only a few bytes" length: 16];
  PASS(deliver(port, isSocket, m),
    "%s: a huge item length is not allocated before the data arrives",
    [kind UTF8String]);

  m = [[first mutableCopy] autorelease];
  item(m, 3, "\0\0\0\1", 4);
  PASS(deliver(port, isSocket, m),
    "%s: a message header shorter than a header closes the connection",
    [kind UTF8String]);

  /* Last: before the fix, the exception left the port's lock held. */
  m = [[first mutableCopy] autorelease];
  header(m, 0, [NSData data]);
  PASS(deliver(port, isSocket, m),
    "%s: a message header announcing no items closes the connection"
    " (no exception leaves the run loop)", [kind UTF8String]);

  PASS([r->messages count] == 1,
    "%s: no message is delivered for the malformed data", [kind UTF8String]);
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

#if	!defined(UNDER_ASAN) && defined(RLIMIT_AS)
  {
    struct rlimit	rl;

    rl.rlim_cur = rl.rlim_max = (rlim_t)3 << 30;
    setrlimit(RLIMIT_AS, &rl);
  }
#endif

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
