/* NSURLSession: the responses an HTTP server sends to a task, with the real
 * work thread and delegate queue of a session, and libcurl.
 *
 * Input: three bytes of options (the task, what the delegate does), then the
 * data sent by the server, with these markers:
 *   0xff 'c'  end of a piece: the client reads what precedes first
 *   0xff 'k'  the rest is for the next request on the same connection
 *   0xff 'n'  end of the connection; the rest is for the next connection
 *
 * No network is used: libcurl is told to connect to a local (Unix domain)
 * socket served by the harness, whatever the URL, and redirects to other
 * schemes than http: and https: are refused.
 *
 * Aborts when an exception is raised in the work thread or leaves a callback
 * of libcurl, when a task does not end after the server has closed, ends
 * twice, or when the session is not released afterwards.
 */
#define	_GNU_SOURCE
#include "fuzz_common.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/un.h>
#include <linux/sockios.h>
#include <curl/curl.h>
#include <dirent.h>
#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <objc/runtime.h>
#include <objc/objc-arc.h>

static char	dir[] = "/tmp/fuzz_urlsession.XXXXXX";
static char	path[100];
static int	listener = -1;
static int	live = 0;

#define	FAIL(...) \
  do { fprintf(stderr, "fuzz_urlsession: " __VA_ARGS__); abort(); } while (0)

enum { NONE, RESPONSE, DATA, REDIRECT };

@interface	NSURLSessionTask (Fuzz)
- (CURL*) _easyHandle;
@end

static pthread_mutex_t	lock = PTHREAD_MUTEX_INITIALIZER;
static int		ended;		/* Number of ends of the task.	*/
static int		invalid;	/* Number of didBecomeInvalid.	*/

static void
count(int *what)
{
  pthread_mutex_lock(&lock);
  (*what)++;
  pthread_mutex_unlock(&lock);
}

static int
get(int *what)
{
  int	v;

  pthread_mutex_lock(&lock);
  v = *what;
  pthread_mutex_unlock(&lock);
  return v;
}

/* Does not answer about redirects. */
@interface	FuzzSessionDelegate : NSObject
{
@public
  int	actAt;		/* The kind of call when to act, or 0.	*/
  int	act;		/* Cancel the task, the session, or refuse.	*/
  int	redirects;
  int	responses;
}
@end

@implementation	FuzzSessionDelegate
- (id) init
{
  count(&live);
  return [super init];
}
- (void) dealloc
{
  pthread_mutex_lock(&lock);
  live--;
  pthread_mutex_unlock(&lock);
  [super dealloc];
}
/* Returns YES to refuse. */
- (BOOL) called: (int)kind session: (NSURLSession*)s task: (NSURLSessionTask*)t
{
  if (get(&ended) > 0)
    FAIL("delegate called (%d) after the end\n", kind);
  if (kind == actAt)
    {
      if (act == 0)
	[t cancel];
      else if (act == 1)
	[s invalidateAndCancel];
      else if (act == 2)
	return YES;
      else
	{
	  [t cancel];
	  return YES;
	}
    }
  return NO;
}
- (void) URLSession: (NSURLSession*)s didBecomeInvalidWithError: (NSError*)e
{
  count(&invalid);
}
- (void) URLSession: (NSURLSession*)s task: (NSURLSessionTask*)t
  didCompleteWithError: (NSError*)e
{
  [e description];
  [[t response] description];
  [[t currentRequest] description];
  count(&ended);
}
- (void) URLSession: (NSURLSession*)s dataTask: (NSURLSessionDataTask*)t
 didReceiveResponse: (NSURLResponse*)r
{
  [r suggestedFilename];
  [[(NSHTTPURLResponse*)r allHeaderFields] description];
  if (responses++ > 0)
    FAIL("more than one response\n");
  if ([self called: RESPONSE session: s task: t])
    [t resumeWithResponseDisposition: NSURLSessionResponseCancel];
  else
    [t resumeWithResponseDisposition: NSURLSessionResponseAllow];
}
- (void) URLSession: (NSURLSession*)s dataTask: (NSURLSessionDataTask*)t
     didReceiveData: (NSData*)d
{
  [[d description] UTF8String];
  [self called: DATA session: s task: t];
}
- (void) URLSession: (NSURLSession*)s
       downloadTask: (NSURLSessionDownloadTask*)t
       didWriteData: (int64_t)w
  totalBytesWritten: (int64_t)total
  totalBytesExpectedToWrite: (int64_t)expected
{
  [self called: DATA session: s task: t];
}
- (void) URLSession: (NSURLSession*)s
       downloadTask: (NSURLSessionDownloadTask*)t
  didFinishDownloadingToURL: (NSURL*)u
{
  [NSData dataWithContentsOfURL: u];
}
- (void) URLSession: (NSURLSession*)s
  taskNeedsNewBodyStream: (NSURLSessionTask*)t
{
  [t resumeWithBodyStream: [NSInputStream inputStreamWithData:
    [NSData dataWithBytes: "y=2" length: 3]]];
}
@end

/* Answers about redirects. */
@interface	FuzzRedirectDelegate : FuzzSessionDelegate
@end
@implementation	FuzzRedirectDelegate
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  willRedirectToResponse: (NSHTTPURLResponse*)response
	 newRequest: (NSURLRequest*)r
{
  NSString	*scheme = [[[r URL] scheme] lowercaseString];

  if ([self called: REDIRECT session: s task: t] || redirects++ > 4
    || !([scheme isEqual: @"http"] || [scheme isEqual: @"https"]))
    r = nil;
  [t resumeWithRedirectRequest: r];
}
@end

static IMP	configure = NULL;

/* -_configureTaskForHTTP */
static void
configureTask(id self, SEL sel)
{
  CURL	*handle;

  ((void (*)(id, SEL))configure)(self, sel);
  handle = [(NSURLSessionTask*)self _easyHandle];
  curl_easy_setopt(handle, CURLOPT_UNIX_SOCKET_PATH, path);
  curl_easy_setopt(handle, CURLOPT_PROXY, "");
  curl_easy_setopt(handle, CURLOPT_MAXREDIRS, 8L);
  curl_easy_setopt(handle, CURLOPT_PROTOCOLS,
    (long)(CURLPROTO_HTTP | CURLPROTO_HTTPS));
  curl_easy_setopt(handle, CURLOPT_REDIR_PROTOCOLS,
    (long)(CURLPROTO_HTTP | CURLPROTO_HTTPS));
}

static IMP	raiseImp = NULL;

/* -[NSException raise]: none is expected in the work thread, but those that
 * NSURL raises and catches itself for a bad string.
 */
static void
checkRaise(id self, SEL sel)
{
  if ([[[NSThread currentThread] name] hasPrefix: @"org.gnustep.NSURLSession"]
    && [[self reason] hasPrefix: @"[NSURL "] == NO)
    FAIL("exception in the work thread: %s: %s\n",
      [[self name] UTF8String], [[self reason] UTF8String]);
  ((void (*)(id, SEL))raiseImp)(self, sel);
  abort();
}

static void
cleanFiles(void)
{
  DIR		*d = opendir(dir);
  struct dirent	*e;

  while (d != NULL && (e = readdir(d)) != NULL)
    {
      char	name[400];

      if (e->d_name[0] != '.' && strcmp(e->d_name, "s") != 0)
	{
	  snprintf(name, sizeof(name), "%s/%s", dir, e->d_name);
	  unlink(name);
	}
    }
  if (d != NULL)
    closedir(d);
}

static void
cleanup(void)
{
  cleanFiles();
  unlink(path);
  rmdir(dir);
}

static void
setup(void)
{
  struct sockaddr_un	sun;
  Method		m;

  if (mkdtemp(dir) == NULL)
    FAIL("mkdtemp: %s\n", strerror(errno));
  setenv("TMPDIR", dir, 1);
  snprintf(path, sizeof(path), "%s/s", dir);
  atexit(cleanup);
  m = class_getInstanceMethod([NSURLSessionTask class],
    sel_registerName("_configureTaskForHTTP"));
  configure = method_setImplementation(m, (IMP)configureTask);
  m = class_getInstanceMethod([NSException class], @selector(raise));
  raiseImp = method_setImplementation(m, (IMP)checkRaise);
  memset(&sun, 0, sizeof(sun));
  sun.sun_family = AF_UNIX;
  strcpy(sun.sun_path, path);
  listener = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK, 0);
  if (listener < 0 || bind(listener, (struct sockaddr*)&sun, sizeof(sun)) < 0
    || listen(listener, 16) < 0)
    FAIL("listen: %s\n", strerror(errno));
}

/* Wait until there is something to read, or to accept. */
static BOOL
readable(int fd, int ms)
{
  struct pollfd	p = { fd, POLLIN, 0 };

  return poll(&p, 1, ms) > 0;
}

/* Send a piece, and give the client the time to read it. */
static void
sendPiece(int fd, const uint8_t *b, size_t len)
{
  int	passes = 0;

  while (get(&ended) == 0 && passes++ < 200)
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
	    return;
	}
      ioctl(fd, SIOCOUTQ, &left);
      if (len == 0 && left == 0)
	return;
      usleep(50);
      while (recv(fd, buf, sizeof(buf), MSG_DONTWAIT) > 0)
	;
    }
}

static const uint8_t *
serve(int fd, const uint8_t *b, const uint8_t *end)
{
  char	buf[4096];

  readable(fd, 100);
  while (recv(fd, buf, sizeof(buf), MSG_DONTWAIT) > 0)
    ;
  for (;;)
    {
      const uint8_t	*p = b;

      while (p < end && !(*p == 0xff && p + 1 < end
	&& (p[1] == 'c' || p[1] == 'n' || p[1] == 'k')))
	p++;
      sendPiece(fd, b, p - b);
      if (p >= end)
	return end;
      b = p + 2;
      if (p[1] == 'n')
	return b;
      if (p[1] == 'k')
	{
	  if (readable(fd, 20) == NO
	    || recv(fd, buf, sizeof(buf), MSG_DONTWAIT) <= 0)
	    return b;
	}
    }
}

static NSURLSessionTask *
makeTask(NSURLSession *s, NSURLRequest *r, int kind)
{
  NSData	*body = [NSData dataWithBytes: "x=1" length: 3];
  GSNSURLSessionDataCompletionHandler	dataHandler;
  GSNSURLSessionDownloadCompletionHandler	fileHandler;

  dataHandler = ^(NSData *d, NSURLResponse *response, NSError *e) {
    [[d description] UTF8String];
    [response suggestedFilename];
    [e description];
    count(&ended);
  };
  fileHandler = ^(NSURL *u, NSURLResponse *response, NSError *e) {
    if (u != nil) [NSData dataWithContentsOfURL: u];
    [response suggestedFilename];
    [e description];
    count(&ended);
  };
  switch (kind)
    {
      default: return [s dataTaskWithRequest: r];
      case 2: return [s dataTaskWithRequest: r completionHandler: dataHandler];
      case 3: return [s downloadTaskWithRequest: r];
      case 4: return [s downloadTaskWithRequest: r
			      completionHandler: fileHandler];
      case 5: return [s uploadTaskWithRequest: r fromData: body];
      case 6: return [s uploadTaskWithStreamedRequest: r];
      case 7: return [s uploadTaskWithRequest: r
				     fromData: body
			    completionHandler: dataHandler];
    }
}

/* libcurl before 8.0.0 reads a header of the previous response, which it has
 * freed, when the first header of a response is a continuation line and the
 * handle is used again (as it is after a redirect).  This is not a bug of
 * NSURLSession, so do not send a continuation line which has no header before.
 */
static void
avoidFoldingBug(uint8_t *b, size_t len)
{
  BOOL		header = NO;	/* The previous line is a header.	*/
  BOOL		colon = NO;
  size_t	start = 0;	/* Of the line.				*/
  size_t	i;

  if (curl_version_info(CURLVERSION_NOW)->version_num >= 0x080000)
    return;
  for (i = 0; i < len; i++)
    {
      if (b[i] == 0xff && i + 1 < len)
	{
	  i++;			/* A marker, which may be in a line.	*/
	  if (start == i - 1)
	    start = i + 1;
	  continue;
	}
      if (i == start && (b[i] == ' ' || b[i] == '\t') && header == NO)
	b[i] = 'X';
      if (b[i] == ':')
	colon = YES;
      if (b[i] == '\n')
	{
	  header = colon && !(len - start > 5 && !memcmp(b + start, "HTTP/", 5));
	  colon = NO;
	  start = i + 1;
	}
    }
}

static void
fuzz_one(NSData *data)
{
  static NSString	*methods[] = { @"GET", @"HEAD", @"POST", @"PUT" };
  NSMutableData		*input = [NSMutableData dataWithData: data];
  const uint8_t		*b = [input bytes];
  size_t		len = [input length];
  const uint8_t		*end = b + len;
  NSMutableURLRequest	*r;
  NSURLSession		*s;
  NSURLSessionTask	*t;
  FuzzSessionDelegate	*d;
  NSAutoreleasePool	*arp;
  id			weak = nil;
  int			waits = 0;
  int			fd;

  if (len < 3)
    return;
  if (listener < 0)
    setup();
  avoidFoldingBug((uint8_t*)[input mutableBytes] + 3, len - 3);
  ended = 0;
  invalid = 0;

  arp = [NSAutoreleasePool new];
  if (b[0] & 0x20)
    d = [FuzzSessionDelegate new];
  else
    d = [FuzzRedirectDelegate new];
  d->actAt = b[1] % 8;
  d->act = (b[1] >> 3) % 4;
  s = [NSURLSession sessionWithConfiguration:
    [NSURLSessionConfiguration defaultSessionConfiguration]
    delegate: (id)d delegateQueue: nil];
  [d release];
  objc_initWeak(&weak, s);
  r = [NSMutableURLRequest requestWithURL:
    [NSURL URLWithString: @"http://www.example.com/a/b.html?q=1"]];
  [r setHTTPMethod: methods[(b[0] >> 3) & 3]];
  t = makeTask(s, r, b[0] & 7);
  [t resume];
  if (b[2] & 1)
    [s finishTasksAndInvalidate];
  if (b[2] & 2)
    [t cancel];
  if (b[2] & 4)
    [s invalidateAndCancel];
  if (b[2] & 8)
    {
      [t retain];
      [arp drain];		/* The session goes before the end.	*/
      arp = [NSAutoreleasePool new];
      [t autorelease];
      s = nil;
    }
  b += 3;

  while (get(&ended) == 0)
    {
      if (readable(listener, 1)
	&& (fd = accept4(listener, NULL, NULL, SOCK_NONBLOCK)) >= 0)
	{
	  waits = 0;
	  b = serve(fd, b, end);
	  close(fd);
	}
      else if (waits++ > 5000)
	FAIL("the task did not end\n");
    }
  [s finishTasksAndInvalidate];
  [arp drain];
  while (readable(listener, 0)
    && (fd = accept4(listener, NULL, NULL, SOCK_NONBLOCK)) >= 0)
    close(fd);

  /* The session and the delegate go once the last calls are done. */
  for (waits = 0; ; waits++)
    {
      id	o;

      arp = [NSAutoreleasePool new];
      o = objc_loadWeak(&weak);
      [arp drain];
      if (o == nil && get(&live) == 0)
	break;
      if (waits > 20000)
	FAIL("%s not released\n", o ? "session" : "delegate");
      usleep(waits < 100 ? 20 : 250);
    }
  objc_destroyWeak(&weak);
  if (get(&ended) != 1 || get(&invalid) > 1)
    FAIL("ended %d times, invalid %d times\n", ended, invalid);
  cleanFiles();
}
