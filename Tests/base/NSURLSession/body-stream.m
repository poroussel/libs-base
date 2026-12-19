/* The delegate may take its time to give the body of a request.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

/* Answers once the body has come. */
static void *
serveBody(void *answer)
{
  char	buf[8192];
  int	fd = accept(rawListener, NULL, NULL);
  long	n = rawReadHeaders(fd, buf, sizeof(buf));

  while (n < (long)sizeof(buf) - 1 && strstr(buf, "hello") == NULL)
    {
      long	k = recv(fd, buf + n, sizeof(buf) - 1 - n, 0);

      if (k <= 0)
	{
	  break;
	}
      n += k;
      buf[n] = '\0';
    }
  send(fd, answer, strlen(answer), MSG_NOSIGNAL);
  close(fd);
  close(rawListener);
  return NULL;
}

static int
bodyServer(const char **answers)
{
  pthread_t	t;
  int		port = rawListen(0);

  pthread_create(&t, NULL, serveBody, (void*)answers[0]);
  pthread_detach(t);
  return port;
}

@interface	StreamDelegate : RawDelegate
@end
@implementation	StreamDelegate
- (void) URLSession: (NSURLSession*)s
  taskNeedsNewBodyStream: (NSURLSessionTask*)t
{
  NSInputStream	*i = [NSInputStream inputStreamWithData:
    [NSData dataWithBytes: "hello" length: 5]];

  [NSThread sleepForTimeInterval: 0.2];
  [i open];
  [t resumeWithBodyStream: i];
}
@end

int
main(void)
{
  START_SET("body stream")
    const char		*answers[] = { "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok", NULL };
    NSMutableURLRequest	*r;
    RawDelegate		*d = [[StreamDelegate new] autorelease];
    NSURLSession	*s;

    s = [NSURLSession sessionWithConfiguration:
      [NSURLSessionConfiguration defaultSessionConfiguration]
      delegate: (id<NSURLSessionDelegate>)d delegateQueue: nil];
    r = [NSMutableURLRequest requestWithURL: [NSURL URLWithString:
      [NSString stringWithFormat: @"http://127.0.0.1:%d/a",
      bodyServer(answers)]]];
    [r setHTTPMethod: @"POST"];
    [[s uploadTaskWithStreamedRequest: r] resume];
    PASS([d wait], "the task ends")
    PASS_EQUAL(d->calls, @"response 200, 2 bytes, end", "it is answered")
  END_SET("body stream")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
