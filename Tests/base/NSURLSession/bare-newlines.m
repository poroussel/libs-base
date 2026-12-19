/* Headers whose lines end with a newline only.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("bare newlines")
    const char	*answer[] = { "HTTP/1.1 200 OK\nContent-Length: 2\n\nok",
      NULL };

    PASS_EQUAL(rawCalls([RawDelegate class], answer),
      @"response 200, 2 bytes, end", "the response is given")
  END_SET("bare newlines")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
