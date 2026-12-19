/* A task ends when the request made after a redirect fails, or when it is
 * cancelled before the delegate has answered.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

/* Cancels instead of answering. */
@interface	CancelDelegate : RawDelegate
@end
@implementation	CancelDelegate
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  willRedirectToResponse: (NSHTTPURLResponse*)response
	 newRequest: (NSURLRequest*)r
{
  [calls appendString: @"redirect, "];
  [t cancel];
}
@end

int
main(void)
{
  START_SET("redirect failure")
    const char	*answers[] = { "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:1/\r\n"
      "Content-Length: 0\r\n\r\n",
      NULL };
    NSString	*calls;

    calls = rawCalls([RawRedirectDelegate class], answers);
    PASS([calls hasPrefix: @"redirect, error "], "redirect to a dead server")
    PASS_EQUAL(rawCalls([CancelDelegate class], answers),
      @"redirect, error -999", "cancelled instead of answering")
  END_SET("redirect failure")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
