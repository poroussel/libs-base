/* A header which is not UTF-8 must not raise an exception in the work thread.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("latin1 header")
    const char	*header[] = { "HTTP/1.1 200 OK\r\nX-A: caf\xe9\r\nContent-Length: 2\r\n\r\nok",
      NULL };
    const char	*status[] = { "HTTP/1.1 200 caf\xe9\r\nContent-Length: 2\r\n\r\nok",
      NULL };

    PASS_EQUAL(rawCalls([RawDelegate class], header),
      @"response 200, 2 bytes, end", "Latin-1 in a header")
    PASS_EQUAL(rawCalls([RawDelegate class], status),
      @"response 200, 2 bytes, end", "Latin-1 in the status line")
  END_SET("latin1 header")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
