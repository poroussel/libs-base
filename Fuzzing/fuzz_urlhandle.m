/* NSURLHandle for http:, https: (by a proxy) and ftp: URLs: what a server
 * sends on the connections of a handle, in the run loop.
 *
 * Input: two bytes of options (the request, what the client does), then the
 * data sent by the server, with these markers:
 *   0xfe 'c'  end of a piece: the rest comes after the next command
 *   0xfe 'n'  the rest is for the next connection (for ftp: the first is the
 *             control connection, the second the data connection)
 *
 * No network is used: the method of NSFileHandle making connections is
 * replaced, and gives one end of a pair of local sockets.
 *
 * Aborts when an exception leaves the run loop, when a load does not end
 * after the server has closed its connections, when a handle connects again
 * and again, or when it is not released.
 */
#include "fuzz_common.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <linux/sockios.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <objc/runtime.h>
#include <objc/objc-arc.h>
#import <GNUstepBase/NSURL+GNUstepBase.h>
#import <GNUstepBase/NSFileHandle+GNUstepBase.h>

#define	FAIL(...) \
  do { fprintf(stderr, "fuzz_urlhandle: " __VA_ARGS__); abort(); } while (0)

#define	MAXCONN	40
#define	FTP	0x01	/* Else http.				*/
#define	WRITE	0x02	/* Send data (POST or STOR).		*/
#define	PROXY	0x04	/* Use a proxy.				*/
#define	TLS	0x08	/* https, by a proxy (a tunnel).	*/
#define	USER	0x10	/* User and password in the URL.	*/
#define	ALL	0x20	/* -setReturnAll:			*/
#define	TWICE	0x40	/* Load again with the same handle.	*/
#define	FORE	0x80	/* Use -loadInForeground.		*/

enum { NONE, CANCEL, RELEASE_HANDLE, CANCEL_RELEASE };

static struct
{
  int		fd;
  const uint8_t	*p;
  const uint8_t	*end;
  int		idle;		/* Calls of feed() since a command.	*/
}			conns[MAXCONN];
static int		count;
static const uint8_t	*rest;
static const uint8_t	*last;
static NSTimeInterval	quiet;		/* When all was sent and closed. */
static NSURLHandle	*handle;
static int		calls;
static int		actAt;
static int		act;

static const uint8_t *
marker(const uint8_t *p, const uint8_t *end, int kind)
{
  for (; p + 1 < end; p++)
    if (p[0] == 0xfe && (p[1] == kind || (kind == 0 && p[1] == 'c')))
      return p;
  return end;
}

@interface	NSFileHandle (Fuzz)
+ (id) fuzzClientAtAddress: (NSString*)a
		   service: (NSString*)s
		  protocol: (NSString*)p;
@end

@implementation	NSFileHandle (Fuzz)
+ (id) fuzzClientAtAddress: (NSString*)a
		   service: (NSString*)s
		  protocol: (NSString*)p
{
  int		fds[2];
  NSFileHandle	*h;

  if (count >= MAXCONN)
    FAIL("the handle connects again and again\n");
  if (a == nil || socketpair(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK, 0, fds) < 0)
    return nil;
  conns[count].fd = fds[0];
  conns[count].p = rest;
  conns[count].end = marker(rest, last, 'n');
  conns[count].idle = 0;
  rest = conns[count].end + 2 < last ? conns[count].end + 2 : last;
  count++;
  quiet = 0.0;
  h = [[[self alloc] initWithFileDescriptor: fds[1] closeOnDealloc: YES]
    autorelease];
  [[NSNotificationQueue defaultQueue] enqueueNotification:
    [NSNotification notificationWithName:
      GSFileHandleConnectCompletionNotification object: h userInfo: nil]
    postingStyle: NSPostASAP];
  return h;
}
@end

/* Called by a timer, as a load may run the run loop itself. */
static void
feed(void)
{
  BOOL	open = NO;
  int	i;

  for (i = 0; i < count; i++)
    {
      char	buf[4096];
      int	pending = 0;
      const uint8_t	*e;

      if (conns[i].fd < 0)
	continue;
      open = YES;
      while (recv(conns[i].fd, buf, sizeof(buf), MSG_DONTWAIT) > 0)
	conns[i].idle = 10;
      if (conns[i].idle++ < 4)
	continue;
      if (ioctl(conns[i].fd, SIOCOUTQ, &pending) == 0 && pending > 0
	&& conns[i].idle < 50)
	continue;		/* Not read yet. */
      if (conns[i].p >= conns[i].end)
	{
	  close(conns[i].fd);
	  conns[i].fd = -1;
	  continue;
	}
      e = marker(conns[i].p, conns[i].end, 'c');
      send(conns[i].fd, conns[i].p, e - conns[i].p,
	MSG_NOSIGNAL | MSG_DONTWAIT);
      conns[i].p = e + 2 < conns[i].end ? e + 2 : conns[i].end;
      conns[i].idle = 0;
    }
  if (open)
    quiet = 0.0;
  else if (quiet == 0.0)
    quiet = [NSDate timeIntervalSinceReferenceDate];
  else if ([NSDate timeIntervalSinceReferenceDate] - quiet > 8.0)
    FAIL("the load does not end\n");
}

@interface	FuzzHandleClient : NSObject
{
@public
  int	ends;
}
@end

@implementation	FuzzHandleClient
- (void) tick: (NSTimer*)t
{
  feed();
}
- (void) step: (NSURLHandle*)h
{
  if (++calls == actAt && act != NONE && handle != nil)
    {
      id	tmp = handle;

      if (act != RELEASE_HANDLE)
	[h cancelLoadInBackground];
      if (act != CANCEL)
	{
	  handle = nil;
	  [tmp release];
	}
    }
}
- (void) URLHandle: (NSURLHandle*)h
  resourceDataDidBecomeAvailable: (NSData*)d
{
  [d hash];
  [self step: h];
}
- (void) URLHandle: (NSURLHandle*)h
  resourceDidFailLoadingWithReason: (NSString*)r
{
  ends++;
  [r length];
  [self step: h];
}
- (void) URLHandleResourceDidBeginLoading: (NSURLHandle*)h
{
}
- (void) URLHandleResourceDidCancelLoading: (NSURLHandle*)h
{
  ends++;
}
- (void) URLHandleResourceDidFinishLoading: (NSURLHandle*)h
{
  ends++;
  [h propertyForKeyIfAvailable: NSHTTPPropertyStatusCodeKey];
  [h propertyForKeyIfAvailable: @"Set-Cookie"];
  [[h availableResourceData] hash];
  [self step: h];
}
@end

static void
quietLog(NSString *s)
{
  /* Some code logs the exceptions of the methods it calls. */
  if ([s rangeOfString: @"ignoring exception"].length > 0
    || [s rangeOfString: @"Problem posting"].length > 0)
    FAIL("%s\n", [s UTF8String]);
}

static void
setup(void)
{
  static BOOL	done = NO;
  Class		c = object_getClass([NSFileHandle class]);

  if (done)
    return;
  done = YES;
  signal(SIGPIPE, SIG_IGN);
  unsetenv("http_proxy");
  unsetenv("https_proxy");
  _NSLog_printf_handler = quietLog;
  method_exchangeImplementations(class_getInstanceMethod(c, @selector(
    fileHandleAsClientInBackgroundAtAddress:service:protocol:)),
    class_getInstanceMethod(c, @selector(
    fuzzClientAtAddress:service:protocol:)));
}

static void
run(FuzzHandleClient *client, int options)
{
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];

  if (options & WRITE)
    [handle writeData: [NSData dataWithBytes: "some data" length: 9]];
  if (options & FORE)
    {
      [handle loadInForeground];
    }
  else
    {
      [handle loadInBackground];
      while ([handle status] == NSURLHandleLoadInProgress)
	{
	  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

	  [loop runMode: NSDefaultRunLoopMode
	     beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.01]];
	  [arp release];
	}
    }
}

static void
fuzz_one(NSData *data)
{
  const uint8_t		*b = [data bytes];
  size_t		len = [data length];
  NSAutoreleasePool	*arp;
  FuzzHandleClient	*client;
  NSTimer		*timer;
  NSString		*s;
  NSURL			*u;
  Class			c;
  id			weak = nil;
  int			options;
  int			i;

  if (len < 2)
    return;
  setup();
  options = b[0];
  if (options & FTP)
    options &= ~(PROXY | TLS);
  actAt = b[1] & 7;
  act = (b[1] >> 3) & 3;
  if (options & FORE)
    act &= CANCEL;	/* The handle is in use: it can't be released. */
  rest = b + 2;
  last = b + len;
  count = 0;
  calls = 0;
  quiet = 0.0;

  arp = [NSAutoreleasePool new];
  client = [[FuzzHandleClient new] autorelease];
  timer = [NSTimer scheduledTimerWithTimeInterval: 0.0001
					   target: client
					 selector: @selector(tick:)
					 userInfo: nil
					  repeats: YES];
  s = [NSString stringWithFormat: @"%@://%@www.example.com/a/b%%20c.txt",
    (options & FTP) ? @"ftp" : (options & TLS) ? @"https" : @"http",
    (options & USER) ? @"user:pass@" : @""];
  u = [NSURL URLWithString: s];
  c = [NSURLHandle URLHandleClassForURL: u];
  handle = [[c alloc] initWithURL: u cached: NO];
  objc_initWeak(&weak, handle);
  if (options & PROXY)
    [handle writeProperty: @"http://proxy:8080" forKey: @"http_proxy"];
  if (options & TLS)
    [handle writeProperty: @"http://proxy:8080" forKey: @"https_proxy"];
  if (options & ALL)
    [handle setReturnAll: YES];
  [handle addClient: (id<NSURLHandleClient>)client];

  NS_DURING
    {
      run(client, options);
      if ((options & TWICE) && handle != nil)
	run(client, options);
    }
  NS_HANDLER
    {
      FAIL("exception: %s: %s\n", [[localException name] UTF8String],
	[[localException reason] UTF8String]);
    }
  NS_ENDHANDLER
  if (client->ends == 0 && handle != nil)
    FAIL("the client was not told of the end\n");
  [timer invalidate];
  [handle release];
  handle = nil;
  for (i = 0; i < 3; i++)	/* Notifications still in the queue. */
    [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
			     beforeDate: [NSDate date]];
  [arp release];
  for (i = 0; i < count; i++)
    if (conns[i].fd >= 0)
      close(conns[i].fd);
  if (objc_loadWeak(&weak) != nil)
    FAIL("the handle is not released\n");
  objc_destroyWeak(&weak);
}
