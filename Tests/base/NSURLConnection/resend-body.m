/* The server asks for authentication before the body has been sent: the
 * request sent with the credential must have the whole body.
 */
#import "Testing.h"
#if	defined(_WIN32)
int main(void) { return 0; }
#else
#include "rawServer.h"

#define	SIZE	4000000

static long	received = 0;
static BOOL	same = YES;

static void *
serve(void *body)
{
  static char	buf[65536];
  struct timeval	tv = { 3, 0 };
  const char	*answer;
  char		*p;
  long		n;
  int		fd;

  fd = accept(rawListener, NULL, NULL);
  rawReadHeaders(fd, buf, 4096);
  answer = "HTTP/1.1 401 No\r\nWWW-Authenticate: Basic realm=\"x\"\r\n"
    "Content-Length: 0\r\n\r\n";
  send(fd, answer, strlen(answer), MSG_NOSIGNAL);
  usleep(300000);
  close(fd);

  fd = accept(rawListener, NULL, NULL);
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  n = rawReadHeaders(fd, buf, sizeof(buf));
  if ((p = strstr(buf, "\r\n\r\n")) != NULL)
    {
      p += 4;
      n -= p - buf;
      while (n > 0 && received + n <= SIZE)
	{
	  if (memcmp(p, (char*)body + received, n) != 0)
	    {
	      same = NO;
	    }
	  received += n;
	  if (received == SIZE)
	    {
	      break;
	    }
	  p = buf;
	  n = recv(fd, buf, sizeof(buf), 0);
	}
      answer = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
      send(fd, answer, strlen(answer), MSG_NOSIGNAL);
    }
  close(fd);
  return NULL;
}

int
main(void)
{
  START_SET("resend body")
    NSMutableData	*body = [NSMutableData dataWithLength: SIZE];
    uint32_t		*b = [body mutableBytes];
    NSMutableURLRequest	*r;
    NSData		*d;
    pthread_t		t;
    uint32_t		i;

    for (i = 0; i < SIZE / 4; i++)
      {
	b[i] = i;
      }
    r = [NSMutableURLRequest requestWithURL: [NSURL URLWithString:
      [NSString stringWithFormat: @"http://u:p@127.0.0.1:%d/a",
      rawListen(4096)]]];
    [r setHTTPMethod: @"POST"];
    [r setHTTPBody: body];
    [r setTimeoutInterval: 15.0];
    pthread_create(&t, NULL, serve, b);
    d = [NSURLConnection sendSynchronousRequest: r
			      returningResponse: NULL
					  error: NULL];
    pthread_join(t, NULL);
    PASS_EQUAL(d, [NSData dataWithBytes: "ok" length: 2], "request answered")
    PASS(received == SIZE && same, "the whole body is sent again")
  END_SET("resend body")
  return 0;
}
#endif
