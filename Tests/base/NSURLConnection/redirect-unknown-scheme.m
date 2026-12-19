/* A redirect to a URL that no protocol handles must end the connection.
 */
#import "Testing.h"
#if	defined(_WIN32)
int main(void) { return 0; }
#else
#include "rawServer.h"

int
main(void)
{
  RawClient	*c;

  START_SET("unknown scheme")
    c = [[RawClient new] autorelease];
    [c run: "HTTP/1.1 302 Found\r\nLocation: unknown:x\r\n"
      "Content-Length: 0\r\n\r\n"];
    PASS(c->done, "a redirect to an unknown scheme ends the connection")
    PASS([c->error code] == NSURLErrorUnsupportedURL, "with an error")
  END_SET("unknown scheme")
  return 0;
}
#endif
