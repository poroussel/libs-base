/* The thread of a session ends, and its delegate is released, when the last
 * reference to the session is that of its task.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

static int
count(int change)
{
  static pthread_mutex_t	lock = PTHREAD_MUTEX_INITIALIZER;
  static int			n = 0;
  int				result;

  pthread_mutex_lock(&lock);
  result = (n += change);
  pthread_mutex_unlock(&lock);
  return result;
}

/* Has no method for the session, so that no call to it keeps the session. */
@interface	CountedDelegate : NSObject
@end
@implementation	CountedDelegate
- (void) dealloc
{
  count(-1);
  [super dealloc];
}
@end

int
main(void)
{
  START_SET("release")
    int		i;

    for (i = 0; i < 5; i++)
      {
	NSAutoreleasePool	*pool = [NSAutoreleasePool new];
	CountedDelegate		*d = [CountedDelegate new];
	int			port = rawListen(0);
	NSURLSession		*s;

	count(1);
	s = [NSURLSession sessionWithConfiguration:
	  [NSURLSessionConfiguration defaultSessionConfiguration]
	  delegate: (id<NSURLSessionDelegate>)d delegateQueue: nil];
	[[s dataTaskWithURL: [NSURL URLWithString: [NSString stringWithFormat:
	  @"http://127.0.0.1:%d/a", port]]] resume];
	[d release];
	[pool release];
	/* Only the task has the session now: end it. */
	[NSThread sleepForTimeInterval: 0.1];
	close(rawListener);
      }
    for (i = 0; i < 500 && count(0) > 0; i++)
      {
	[NSThread sleepForTimeInterval: 0.01];
      }
    PASS(count(0) == 0, "every delegate is released")
  END_SET("release")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
