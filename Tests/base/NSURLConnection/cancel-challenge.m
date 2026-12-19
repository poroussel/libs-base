/* The challenge given to the delegate can be used after cancelling the
 * connection.
 */
#import "Testing.h"
#if	defined(_WIN32)
int main(void) { return 0; }
#else
#include "rawServer.h"
#include <objc/runtime.h>

#if	defined(__GNUSTEP_RUNTIME__)
#include <objc/objc-arc.h>
#define	WEAK	1
#endif

static BOOL	challenged = NO;

@interface	Client : NSObject
@end
@implementation	Client
- (void) connection: (NSURLConnection*)c
  didReceiveAuthenticationChallenge: (NSURLAuthenticationChallenge*)a
{
#if	WEAK
  id	weak = nil;

  objc_initWeak(&weak, a);
  [c cancel];
  PASS(objc_loadWeak(&weak) != nil,
    "the challenge is still there after -cancel")
  objc_destroyWeak(&weak);
#else
  [c cancel];
  PASS([a protectionSpace] != nil,
    "the challenge is still there after -cancel")
#endif
  challenged = YES;
}
@end

int
main(void)
{
  START_SET("cancel in a challenge")
    const char	*answers[] = { "HTTP/1.1 401 No\r\n"
      "WWW-Authenticate: Basic realm=\"x\"\r\nContent-Length: 0\r\n\r\n",
      NULL };
    NSDate	*limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];

    [NSURLConnection connectionWithRequest: [NSURLRequest requestWithURL:
      [NSURL URLWithString: [NSString stringWithFormat:
      @"http://127.0.0.1:%d/a", rawServer(answers)]]]
      delegate: [[Client new] autorelease]];
    while (challenged == NO && [limit timeIntervalSinceNow] > 0.0)
      {
	[[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
				 beforeDate: limit];
      }
    PASS(challenged, "the delegate was asked")
  END_SET("cancel in a challenge")
  return 0;
}
#endif
