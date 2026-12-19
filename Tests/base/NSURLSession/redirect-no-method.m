/* Redirects are followed if the delegate has no method to answer, but not
 * without limit, nor to a file, nor with the credentials for another server.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("redirect no method")
    const char	*answers[] = { "HTTP/1.1 302 Found\r\nLocation: /b\r\nContent-Length: 0\r\n\r\n",
      "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok",
      NULL };

    PASS_EQUAL(rawCalls([RawDelegate class], answers),
      @"response 200, 2 bytes, end", "the redirect is followed")

    {
      const char	*loop[RAW_ANSWERS + 1] = { NULL };
      const char	*file[] = { "HTTP/1.1 302 Found\r\n"
	"Location: file:///etc/passwd\r\nContent-Length: 0\r\n\r\n", NULL };
      const char	*ok[] = { "HTTP/1.1 200 OK\r\n"
	"Content-Length: 2\r\n\r\nok", NULL };
      char		away[200];
      const char	*other[] = { away, NULL };
      NSMutableURLRequest	*r;
      RawDelegate	*d = [[RawDelegate new] autorelease];
      NSURLSession	*s;
      int		i;

      for (i = 0; i < RAW_ANSWERS; i++)
	{
	  loop[i] = answers[0];
	}
      PASS_EQUAL(rawCalls([RawDelegate class], loop), @"error -1007",
	"too many redirects")
      PASS_EQUAL(rawCalls([RawDelegate class], file), @"response 302, end",
	"a redirect to a file is not followed")

      snprintf(away, sizeof(away), "HTTP/1.1 302 Found\r\n"
	"Location: http://127.0.0.1:%d/\r\nContent-Length: 0\r\n\r\n",
	rawServer(ok));
      r = [NSMutableURLRequest requestWithURL: [NSURL URLWithString:
	[NSString stringWithFormat: @"http://127.0.0.1:%d/a",
	rawServer(other)]]];
      [r setValue: @"Bearer token" forHTTPHeaderField: @"Authorization"];
      [r setValue: @"a=b" forHTTPHeaderField: @"Cookie"];
      [r setValue: @"kept" forHTTPHeaderField: @"X-Other"];
      s = [NSURLSession sessionWithConfiguration:
	[NSURLSessionConfiguration defaultSessionConfiguration]
	delegate: (id<NSURLSessionDelegate>)d delegateQueue: nil];
      [[s dataTaskWithRequest: r] resume];
      PASS([d wait] && strstr(rawRequest, "kept") != NULL,
	"the redirect to another server is followed")
      PASS(strstr(rawRequest, "Bearer") == NULL
	&& strstr(rawRequest, "a=b") == NULL, "without the credentials")
    }
  END_SET("redirect no method")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
