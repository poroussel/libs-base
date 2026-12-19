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
static const char	**rawAnswers;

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

/* One answer for each connection, and then none. */
static void *
rawServe(void *unused)
{
  const char	**answer;

  for (answer = rawAnswers; *answer != NULL; answer++)
    {
      char	buf[8192];
      int	fd = accept(rawListener, NULL, NULL);

      rawReadHeaders(fd, buf, sizeof(buf));
      send(fd, *answer, strlen(*answer), MSG_NOSIGNAL);
      close(fd);
    }
  close(rawListener);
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
  pthread_t	t;
  int		port = rawListen(0);

  rawAnswers = answers;
  pthread_create(&t, NULL, rawServe, NULL);
  pthread_detach(t);
  return port;
}

/* A delegate which answers the first challenge with a credential. */
@interface	RawClient : NSObject
{
@public
  BOOL		done;
  NSError	*error;
  int		status;
}
@end

@implementation	RawClient
- (void) connection: (NSURLConnection*)c didFailWithError: (NSError*)e
{
  error = [e retain];
  done = YES;
}
- (void) connectionDidFinishLoading: (NSURLConnection*)c
{
  done = YES;
}
- (void) connection: (NSURLConnection*)c
 didReceiveResponse: (NSURLResponse*)r
{
  status = [(NSHTTPURLResponse*)r statusCode];
}
- (void) connection: (NSURLConnection*)c
  didReceiveAuthenticationChallenge: (NSURLAuthenticationChallenge*)a
{
  if ([a previousFailureCount] == 0)
    {
      [[a sender] useCredential:
	[NSURLCredential credentialWithUser: @"u" password: @"p"
		persistence: NSURLCredentialPersistenceNone]
	forAuthenticationChallenge: a];
    }
  else
    {
      [[a sender] continueWithoutCredentialForAuthenticationChallenge: a];
    }
}
- (void) run: (const char*)answer
{
  const char		*answers[2] = { answer, NULL };
  NSURLConnection	*c;
  NSDate		*limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];

  c = [NSURLConnection connectionWithRequest: [NSURLRequest requestWithURL:
    [NSURL URLWithString: [NSString stringWithFormat: @"http://127.0.0.1:%d/a",
    rawServer(answers)]]] delegate: self];
  while (done == NO && [limit timeIntervalSinceNow] > 0.0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
			       beforeDate: limit];
    }
  [c cancel];
}
@end
