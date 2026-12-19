/* A server sending given bytes: the answers of a server that does not behave
 * like SimpleWebServer.
 */
#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static int		rawListener = -1;

/* Reads until the end of the headers.  Returns the number of bytes read. */
static long
rawReadHeaders(int fd, char *buf, long size)
{
  long	n = 0;

  buf[0] = '\0';
  while (strstr(buf, "\r\n\r\n") == NULL)
    {
      long	k = recv(fd, buf + n, size - 1 - n, 0);

      if (k <= 0)
	{
	  break;
	}
      n += k;
      buf[n] = '\0';
    }
  return n;
}

#define	RAW_ANSWERS	30

/* The last request received. */
static char	rawRequest[8192];

struct rawServer
{
  int		listener;
  const char	*answers[RAW_ANSWERS + 1];
};

/* One answer for each connection, and then none. */
static void *
rawServe(void *arg)
{
  struct rawServer	*server = arg;
  int			i;

  for (i = 0; server->answers[i] != NULL; i++)
    {
      char	buf[8192];
      int	fd = accept(server->listener, NULL, NULL);

      rawReadHeaders(fd, buf, sizeof(buf));
      memcpy(rawRequest, buf, sizeof(buf));
      send(fd, server->answers[i], strlen(server->answers[i]), MSG_NOSIGNAL);
      close(fd);
    }
  close(server->listener);
  free(server);
  return NULL;
}

/* Listen on a free port of 127.0.0.1, which is returned. */
static int
rawListen(int receiveBuffer)
{
  struct sockaddr_in	sin;
  socklen_t		len = sizeof(sin);

  memset(&sin, 0, sizeof(sin));
  sin.sin_family = AF_INET;
  sin.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  rawListener = socket(AF_INET, SOCK_STREAM, 0);
  if (receiveBuffer > 0)
    {
      setsockopt(rawListener, SOL_SOCKET, SO_RCVBUF, &receiveBuffer,
	sizeof(receiveBuffer));
    }
  bind(rawListener, (struct sockaddr*)&sin, sizeof(sin));
  listen(rawListener, 5);
  getsockname(rawListener, (struct sockaddr*)&sin, &len);
  return ntohs(sin.sin_port);
}

/* Serve the answers (up to NULL) in another thread.  Returns the port. */
static inline int
rawServer(const char **answers)
{
  struct rawServer	*server = calloc(1, sizeof(*server));
  pthread_t		t;
  int			port = rawListen(0);
  int			i;

  server->listener = rawListener;
  for (i = 0; i < RAW_ANSWERS && answers[i] != NULL; i++)
    {
      server->answers[i] = answers[i];
    }
  pthread_create(&t, NULL, rawServe, server);
  pthread_detach(t);
  return port;
}

/* A delegate which writes down what it is told, without the redirects. */
@interface	RawDelegate : NSObject
{
@public
  NSMutableString	*calls;
  NSConditionLock	*done;
}
@end

@implementation	RawDelegate
- (id) init
{
  calls = [NSMutableString new];
  done = [[NSConditionLock alloc] initWithCondition: 0];
  return self;
}
- (void) dealloc
{
  [calls release];
  [done release];
  [super dealloc];
}
- (void) URLSession: (NSURLSession*)s
	   dataTask: (NSURLSessionDataTask*)t
 didReceiveResponse: (NSURLResponse*)r
{
  [calls appendFormat: @"response %d, ",
    (int)[(NSHTTPURLResponse*)r statusCode]];
  [t resumeWithResponseDisposition: NSURLSessionResponseAllow];
}
- (void) URLSession: (NSURLSession*)s
	   dataTask: (NSURLSessionDataTask*)t
     didReceiveData: (NSData*)d
{
  [calls appendFormat: @"%lu bytes, ", (unsigned long)[d length]];
}
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  didCompleteWithError: (NSError*)e
{
  [done lock];
  if (e == nil)
    [calls appendString: @"end"];
  else
    [calls appendFormat: @"error %d", (int)[e code]];
  [done unlockWithCondition: 1];
}
/* Wait for the end of the task (5 seconds at most). */
- (BOOL) wait
{
  if ([done lockWhenCondition: 1
		   beforeDate: [NSDate dateWithTimeIntervalSinceNow: 5.0]])
    {
      [done unlock];
      return YES;
    }
  return NO;
}
@end

/* Follows the redirects. */
@interface	RawRedirectDelegate : RawDelegate
@end
@implementation	RawRedirectDelegate
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  willRedirectToResponse: (NSHTTPURLResponse*)response
	 newRequest: (NSURLRequest*)r
{
  [calls appendString: @"redirect, "];
  [t resumeWithRedirectRequest: r];
}
@end

/* What the delegate is told for these answers. */
static inline NSString *
rawCalls(Class delegateClass, const char **answers)
{
  RawDelegate	*d = [[delegateClass new] autorelease];
  NSURLSession	*s;

  s = [NSURLSession sessionWithConfiguration:
    [NSURLSessionConfiguration defaultSessionConfiguration]
    delegate: (id<NSURLSessionDelegate>)d delegateQueue: nil];
  [[s dataTaskWithURL: [NSURL URLWithString: [NSString stringWithFormat:
    @"http://127.0.0.1:%d/a", rawServer(answers)]]] resume];
  if ([d wait] == NO)
    {
      return @"no end";
    }
  return d->calls;
}
