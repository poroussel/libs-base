/* A watcher which runs the loop again, in the same mode, while it is
 * triggered: what the nested run did must not be done again, and may have
 * removed watchers. */
#import <Foundation/Foundation.h>
#import "Testing.h"

@interface	Watcher : NSObject <RunLoopEvents>
{
@public
  unsigned	triggered;
}
@end

static BOOL	nest = YES;	/* For the first one triggered. */

@implementation	Watcher
- (void) receivedEvent: (void*)data
		  type: (RunLoopEventType)type
		 extra: (void*)extra
	       forMode: (NSString*)mode
{
  triggered++;
  if (nest)
    {
      nest = NO;
      [[NSRunLoop currentRunLoop] runMode: mode
			       beforeDate: [NSDate distantPast]];
    }
}
- (BOOL) runLoopShouldBlock: (BOOL*)trigger
{
  *trigger = YES;
  return NO;
}
@end

int
main()
{
  START_SET("nested triggers")
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];
  Watcher	*w[4];
  unsigned	i;
  unsigned	total = 0;

  for (i = 0; i < 4; i++)
    {
      w[i] = AUTORELEASE([Watcher new]);
      [loop addEvent: (void*)w[i] type: ET_TRIGGER watcher: w[i]
	forMode: NSDefaultRunLoopMode];
    }
  [loop runMode: NSDefaultRunLoopMode beforeDate: [NSDate distantPast]];
  for (i = 0; i < 4; i++)
    {
      total += w[i]->triggered;
      [loop removeEvent: (void*)w[i] type: ET_TRIGGER
	forMode: NSDefaultRunLoopMode all: YES];
    }
  /* One by the first run, then all by the nested one. */
  if (total != 5) NSLog(@"triggered %u times", total);
  PASS(total == 5, "what a nested run did is not done again")
  END_SET("nested triggers")
  return 0;
}
