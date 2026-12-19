/* A 1xx response whose headers end in an unusual way must not be parsed
 * again and again.
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSMime.h>
#import "Testing.h"
#include <string.h>
#ifndef	_WIN32
#include <unistd.h>
#endif

int
main(void)
{
  START_SET("http continue loop")
    const char		*first = "HTTP/1.1 100 Continue\r\n \r\r\n";
    const char		*second = "HTTP/1.1 200 OK\r\n"
      "Content-Length: 2\r\n\r\nok";
    GSMimeParser	*p = [[GSMimeParser new] autorelease];
    GSMimeDocument	*d;

#ifndef	_WIN32
    alarm(3);			/* The loop also used all the memory. */
#endif
    [p setIsHttp];
    PASS([p parse: [NSData dataWithBytes: first length: strlen(first)]],
      "more data is wanted after a 1xx response")
    [p parse: [NSData dataWithBytes: second length: strlen(second)]];
    PASS([p isComplete], "the final response is parsed")
    d = [p mimeDocument];
    PASS_EQUAL([[d headerNamed: @"http"] value], @"1.1 200 OK",
      "it has the final status")
    PASS_EQUAL([d convertToText], @"ok", "it has the body")
  END_SET("http continue loop")
  return 0;
}
