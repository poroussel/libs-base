/* -invalidateAndCancel ends all the tasks which wait for the delegate to
 * answer about a redirect.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

#define	COUNT	4

@interface	WaitDelegate : NSObject
{
@public
  NSConditionLock	*asked;
  NSConditionLock	*ended;
}
@end
@implementation	WaitDelegate
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  willRedirectToResponse: (NSHTTPURLResponse*)response
	 newRequest: (NSURLRequest*)r
{
  [asked lock];
  [asked unlockWithCondition: [asked condition] + 1];
}
- (void) URLSession: (NSURLSession*)s
	       task: (NSURLSessionTask*)t
  didCompleteWithError: (NSError*)e
{
  [ended lock];
  [ended unlockWithCondition: [ended condition] + 1];
}
@end

int
main(void)
{
  START_SET("invalidate waiting")
    NSMutableArray	*tasks = [NSMutableArray array];
    WaitDelegate	*d = [[WaitDelegate new] autorelease];
    NSURLSession	*s;
    int			i;

    d->asked = [[NSConditionLock alloc] initWithCondition: 0];
    d->ended = [[NSConditionLock alloc] initWithCondition: 0];
    s = [NSURLSession sessionWithConfiguration:
      [NSURLSessionConfiguration defaultSessionConfiguration]
      delegate: (id<NSURLSessionDelegate>)d delegateQueue: nil];
    for (i = 0; i < COUNT; i++)
      {
	const char	*answers[] = { "HTTP/1.1 302 Found\r\n"
	  "Location: /b\r\nContent-Length: 0\r\n\r\n", NULL };

	[tasks addObject: [s dataTaskWithURL: [NSURL URLWithString:
	  [NSString stringWithFormat: @"http://127.0.0.1:%d/a",
	  rawServer(answers)]]]];
	[(NSURLSessionTask*)[tasks lastObject] resume];
	if ([d->asked lockWhenCondition: i + 1
			     beforeDate: [NSDate dateWithTimeIntervalSinceNow: 5.0]])
	  {
	    [d->asked unlock];
	  }
      }
    [NSThread sleepForTimeInterval: 0.2];	/* Let the transfers complete */
    [s invalidateAndCancel];
    PASS([d->ended lockWhenCondition: COUNT
			  beforeDate: [NSDate dateWithTimeIntervalSinceNow: 5.0]],
      "every task ends")
  END_SET("invalidate waiting")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
