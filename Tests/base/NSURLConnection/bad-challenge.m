/* A 401 without a challenge we understand must not raise an exception in the
 * run loop, when the delegate gives a credential.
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

  START_SET("bad challenge")
    c = [[RawClient new] autorelease];
    PASS_RUNS([c run: "HTTP/1.1 401 No\r\nContent-Length: 0\r\n\r\n"],
      "no exception for a 401 without WWW-Authenticate")
    PASS(c->done && c->error == nil && c->status == 401,
      "the 401 is given to the delegate")

    c = [[RawClient new] autorelease];
    PASS_RUNS([c run: "HTTP/1.1 401 No\r\nWWW-Authenticate: Unknown x=y\r\n"
      "Content-Length: 0\r\n\r\n"],
      "no exception for an unknown method of authentication")
    PASS(c->done && c->error == nil && c->status == 401,
      "the 401 is given to the delegate")
  END_SET("bad challenge")
  return 0;
}
#endif
