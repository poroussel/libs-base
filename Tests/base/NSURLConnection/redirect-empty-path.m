/* A redirect to a URL for which adding the missing path does not work must not
 * go on for ever.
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

  START_SET("empty path")
    c = [[RawClient new] autorelease];
    [c run: "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:1#?\r\n"
      "Content-Length: 0\r\n\r\n"];
    PASS(c->done && c->error != nil,
      "a redirect to a URL with no path and a '?' in its fragment ends")

    c = [[RawClient new] autorelease];
    [c run: "HTTP/1.1 302 Found\r\nLocation: https:x\r\n"
      "Content-Length: 0\r\n\r\n"];
    PASS(c->done && c->error != nil,
      "a redirect to a URL with no host nor path ends")
  END_SET("empty path")
  return 0;
}
#endif
