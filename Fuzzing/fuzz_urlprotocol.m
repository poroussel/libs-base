/* NSURLConnection and NSURLProtocol: the responses an HTTP server sends,
 * with a real connection scheduled in the run loop.
 *
 * Input: three bytes of options (the request, what the delegate does),
 * then the data sent by the server, with these markers:
 *   0xff 'c'  end of a piece: the client reads what precedes first
 *   0xff 'n'  end of the connection; the rest is for the next connection
 *             (after a redirect, or when answering an authentication
 *             challenge)
 *
 * No network, file or daemon is used: every stream, whatever the host and
 * port, goes to a local (Unix domain) socket served by the harness, host
 * names are not looked up, cookies are not stored on disk, and redirects
 * to file: and ftp: URLs are refused.
 *
 * Aborts when an exception leaves the run loop, when the connection does
 * not end after the server has closed, when the delegate is told of the end
 * twice or called after it, and when the connection is leaked.
 */
#define	_GNU_SOURCE	/* For accept4() */
#include "fuzz_common.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/un.h>
#include <linux/sockios.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <objc/runtime.h>

@interface	NSStream (FuzzLocal)
+ (void) getLocalStreamsToPath: (NSString*)path
		   inputStream: (NSInputStream**)inputStream
		  outputStream: (NSOutputStream**)outputStream;
@end

static char	dir[] = "/tmp/fuzz_urlprotocol.XXXXXX";
static char	path[100];
static int	listener = -1;
static int	live = 0;	/* Number of delegates.	*/

#define	FAIL(...) \
  do { fprintf(stderr, "fuzz_urlprotocol: " __VA_ARGS__); abort(); } while (0)

enum { RESPONSE = 1, DATA, REDIRECT, CHALLENGE };

@interface	NSObject (FuzzDelegate)
- (void) connection: (NSURLConnection*)c
  didReceiveAuthenticationChallenge: (NSURLAuthenticationChallenge*)a;
@end

@interface	FuzzDelegate : NSObject
{
@public
  int	cancelAt;	/* The kind of call when to cancel, or 0.	*/
  int	auth;
  int	redirects;
  BOOL	refuse;
  BOOL	done;
  BOOL	cancelled;
}
@end

@implementation	FuzzDelegate
- (id) init
{
  live++;
  return [super init];
}
- (void) dealloc
{
  live--;
  [super dealloc];
}
- (void) called: (int)kind on: (NSURLConnection*)c
{
  if (done || cancelled)
    FAIL("delegate called (%d) after the end\n", kind);
  if (kind == cancelAt)
    {
      cancelled = YES;
      [c cancel];
    }
}
- (void) connection: (NSURLConnection*)c didFailWithError: (NSError*)e
{
  [self called: 0 on: c];
  [e description];
  done = YES;
}
- (void) connectionDidFinishLoading: (NSURLConnection*)c
{
  [self called: 0 on: c];
  done = YES;
}
- (void) connection: (NSURLConnection*)c
 didReceiveResponse: (NSURLResponse*)r
{
  [r suggestedFilename];
  [r textEncodingName];
  [r description];
  [self called: RESPONSE on: c];
}
- (void) connection: (NSURLConnection*)c didReceiveData: (NSData*)d
{
  if ([d length] > 0)
    {
      /* Have AddressSanitizer look at all of it. */
      [[d description] UTF8String];
    }
  [self called: DATA on: c];
}
- (NSURLRequest*) connection: (NSURLConnection*)c
	     willSendRequest: (NSURLRequest*)r
	    redirectResponse: (NSURLResponse*)response
{
  NSString	*s = [[r URL] scheme];

  [self called: REDIRECT on: c];
  if ([s isEqual: @"file"] || [s isEqual: @"ftp"])
    return nil;
  if (response != nil && (refuse || redirects++ > 4))
    return nil;
  return r;
}
- (void) connection: (NSURLConnection*)c
  didReceiveAuthenticationChallenge: (NSURLAuthenticationChallenge*)a
{
  [[a protectionSpace] description];
  [[a protectionSpace] realm];
  [self called: CHALLENGE on: c];
  switch (auth)
    {
      case 0:
	[super connection: c didReceiveAuthenticationChallenge: a];
	break;
      case 1:
	if ([a previousFailureCount] < 2)
	  [[a sender] useCredential:
	    [NSURLCredential credentialWithUser: @"u" password: @"p"
		    persistence: NSURLCredentialPersistenceNone]
	    forAuthenticationChallenge: a];
	else
	  [[a sender]
	    continueWithoutCredentialForAuthenticationChallenge: a];
	break;
      case 2:
	[[a sender] continueWithoutCredentialForAuthenticationChallenge: a];
	break;
      case 3:
	[[a sender] cancelAuthenticationChallenge: a];
	break;
    }
}
@end

static NSHost	*fuzzHost = nil;

static id
hostLookup(id cls, SEL sel, NSString *name)
{
  return fuzzHost;
}

static id
noCenter(id cls, SEL sel)
{
  return nil;
}

static void
nothing(id self, SEL sel)
{
}

static void
getStreams(id cls, SEL sel, NSHost *host, NSInteger port,
  NSInputStream **ip, NSOutputStream **op)
{
  [NSStream getLocalStreamsToPath: [NSString stringWithUTF8String: path]
		      inputStream: ip
		     outputStream: op];
}

static void
replace(Class c, const char *name, IMP imp)
{
  Method	m = class_getInstanceMethod(c, sel_registerName(name));

  if (m == NULL)
    FAIL("no method %s\n", name);
  method_setImplementation(m, imp);
}

static void
cleanup(void)
{
  unlink(path);
  rmdir(dir);
}

static void
setup(void)
{
  struct sockaddr_un	sun;
  Class			meta;

  fuzzHost = [[NSHost hostWithAddress: @"127.0.0.1"] retain];
  meta = object_getClass([NSHost class]);
  replace(meta, "hostWithName:", (IMP)hostLookup);
  replace(meta, "hostWithAddress:", (IMP)hostLookup);
  replace(meta, "cachedHostWithName:", (IMP)hostLookup);
  replace(object_getClass([NSStream class]),
    "getStreamsToHost:port:inputStream:outputStream:", (IMP)getStreams);
  replace(object_getClass([NSDistributedNotificationCenter class]),
    "defaultCenter", (IMP)noCenter);
  replace([NSHTTPCookieStorage class], "_updateFromCookieStore",
    (IMP)nothing);
  replace([NSHTTPCookieStorage class], "_updateToCookieStore", (IMP)nothing);

  if (mkdtemp(dir) == NULL)
    FAIL("mkdtemp: %s\n", strerror(errno));
  snprintf(path, sizeof(path), "%s/s", dir);
  atexit(cleanup);
  memset(&sun, 0, sizeof(sun));
  sun.sun_family = AF_UNIX;
  strcpy(sun.sun_path, path);
  listener = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK, 0);
  if (listener < 0 || bind(listener, (struct sockaddr*)&sun, sizeof(sun)) < 0
    || listen(listener, 16) < 0)
    FAIL("listen: %s\n", strerror(errno));
}

static void
pass(double limit)
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

  NS_DURING
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
	beforeDate: [NSDate dateWithTimeIntervalSinceNow: limit]];
    }
  NS_HANDLER
    {
      FAIL("exception left the run loop: %s: %s\n",
	[[localException name] UTF8String],
	[[localException reason] UTF8String]);
    }
  NS_ENDHANDLER
  [arp drain];
}

/* Send a piece, and let the client read it.  Returns NO if it has closed
 * the connection.
 */
static BOOL
sendPiece(int fd, const uint8_t *b, size_t len)
{
  int	passes = 0;

  for (;;)
    {
      char	buf[4096];
      int	left = 0;

      if (len > 0)
	{
	  ssize_t	n = send(fd, b, len, MSG_DONTWAIT | MSG_NOSIGNAL);

	  if (n > 0)
	    {
	      b += n;
	      len -= n;
	    }
	  else if (n < 0 && errno != EAGAIN && errno != EINTR)
	    return NO;
	}
      ioctl(fd, SIOCOUTQ, &left);
      if (len == 0 && left == 0)
	return YES;
      pass(0.01);
      while (recv(fd, buf, sizeof(buf), MSG_DONTWAIT) > 0)
	;
      if (++passes > 200)
	return NO;
    }
}

static void
fuzz_one(NSData *data)
{
  static NSString	*methods[] = { @"GET", @"HEAD", @"POST", @"POST" };
  const uint8_t		*b = [data bytes];
  size_t		len = [data length];
  const uint8_t		*end = b + len;
  NSMutableURLRequest	*r;
  NSURLConnection	*c;
  FuzzDelegate		*d;
  NSAutoreleasePool	*arp;
  int			fd = -1;
  int			passes = 0;
  int			opts;
  NSString		*url;

  if (len < 3)
    return;
  if (listener < 0)
    setup();
  opts = b[0];

  arp = [NSAutoreleasePool new];
  url = [NSString stringWithFormat: @"http://%@www.example.com%@",
    (opts & 4) ? @"user:pass@" : @"", (opts & 8) ? @"" : @"/a/b.html?q=1"];
  r = [NSMutableURLRequest requestWithURL: [NSURL URLWithString: url]];
  [r setHTTPMethod: methods[opts & 3]];
  if ((opts & 3) == 2)
    [r setHTTPBody: [NSData dataWithBytes: "x=1" length: 3]];
  else if ((opts & 3) == 3)
    [r setHTTPBodyStream: [NSInputStream inputStreamWithData:
      [NSData dataWithBytes: "x=1" length: 3]]];
  d = [FuzzDelegate new];
  d->cancelAt = b[1] % 8;
  d->refuse = (b[1] & 8) ? YES : NO;
  d->auth = b[2] % 4;
  b += 3;
  c = [[NSURLConnection alloc] initWithRequest: r delegate: d];
  [arp drain];

  while (d->done == NO && d->cancelled == NO)
    {
      int	n = accept4(listener, NULL, NULL, SOCK_NONBLOCK);

      if (n >= 0)
	{
	  BOOL	more = YES;

	  passes = 0;
	  fd = n;
	  while (more)
	    {
	      const uint8_t	*p = b;
	      size_t		l;

	      while (p < end && !(*p == 0xff && p + 1 < end
		&& (p[1] == 'c' || p[1] == 'n')))
		p++;
	      more = (p < end && p[1] == 'c') ? YES : NO;
	      l = p - b;
	      if (sendPiece(fd, b, l) == NO && more)
		{
		  /* Closed by the client: skip to the next connection. */
		  while (p < end && !(*p == 0xff && p + 1 < end
		    && p[1] == 'n'))
		    p++;
		  more = NO;
		}
	      b = (p < end) ? p + 2 : end;
	    }
	  close(fd);
	}
      else if (passes++ > 300)
	FAIL("the connection did not end\n");
      if (d->done == NO && d->cancelled == NO)
	pass(0.01);
    }
  /* Connections made but not accepted. */
  while ((fd = accept4(listener, NULL, NULL, SOCK_NONBLOCK)) >= 0)
    close(fd);

  arp = [NSAutoreleasePool new];
  [c cancel];
  [c release];
  [d release];
  {
    NSHTTPCookieStorage	*s = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    NSEnumerator	*e = [[s cookies] objectEnumerator];
    NSHTTPCookie	*k;

    while ((k = [e nextObject]) != nil)
      [s deleteCookie: k];
  }
  [arp drain];
  if (live != 0)
    {
      live = 0;
      FAIL("connection leaked\n");
    }
}
