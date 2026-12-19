/* A 3xx response without a Location to go to is the response.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("redirect no location")
    const char	*notModified[] = { "HTTP/1.1 304 Not Modified\r\nETag: x\r\n\r\n",
      NULL };
    const char	*found[] = { "HTTP/1.1 302 Found\r\nContent-Length: 2\r\n\r\nok",
      NULL };
    const char	*bad[] = { "HTTP/1.1 302 Found\r\nLocation: http://[\r\n"
      "Content-Length: 2\r\n\r\nok",
      NULL };

    PASS_EQUAL(rawCalls([RawDelegate class], notModified),
      @"response 304, end", "304 Not Modified")
    PASS_EQUAL(rawCalls([RawDelegate class], found),
      @"response 302, 2 bytes, end", "302 without Location")
    PASS_EQUAL(rawCalls([RawDelegate class], bad),
      @"response 302, 2 bytes, end", "302 with a bad Location")
  END_SET("redirect no location")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
