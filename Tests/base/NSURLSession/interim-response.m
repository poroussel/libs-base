/* Interim responses (1xx) are not the response of the task.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("interim response")
    const char	*early[] = { "HTTP/1.1 103 Early Hints\r\nLink: x\r\n\r\n"
      "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok",
      NULL };

    PASS_EQUAL(rawCalls([RawDelegate class], early),
      @"response 200, 2 bytes, end", "only the final response is given")
  END_SET("interim response")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
