/* A task which was not started can outlive its session.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	GS_HAVE_NSURLSESSION && !defined(_WIN32)
#include "rawServer.h"

int
main(void)
{
  START_SET("task without session")
    NSAutoreleasePool	*pool = [NSAutoreleasePool new];
    NSURLSession	*s;
    NSURLSessionTask	*t;

    s = [[NSURLSession sessionWithConfiguration:
      [NSURLSessionConfiguration defaultSessionConfiguration]] retain];
    t = [[s dataTaskWithURL: [NSURL URLWithString: @"http://127.0.0.1:1/"]]
      retain];
    [s allTasks];		/* Wait for the work thread */
    [pool release];
    [s release];
    PASS([t performSelector: @selector(_session)] == nil,
      "it forgets the session")
    PASS_RUNS([t cancel]; [t resume], "it can be cancelled")
    [t release];
  END_SET("task without session")
  return 0;
}
#else
int
main(void)
{
  return 0;
}
#endif
