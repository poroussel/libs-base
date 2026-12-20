/* A client which is unregistered while a notification is sent to it must not
 * be deallocated until it was. */
#import "gdnc_test.h"

static GDNCServer	*server;
static BOOL		ended = NO;
static unsigned		during = 0;	/* Deallocated during the call.	*/

@interface	LeavingClient : TestClient
@end
@implementation	LeavingClient
/* As when a request is received while waiting to write. */
- (oneway void) postNotificationName: (NSString*)name
			      object: (NSString*)object
			    userInfo: (NSData*)info
			    selector: (NSString*)aSelector
				  to: (uint64_t)observer
{
  [server unregisterClient: (id<GDNCClient>)self];
  during = deallocated;
  ended = YES;
}
@end

int
main(void)
{
  START_SET("lifetime")
  LeavingClient		*c = [LeavingClient new];
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];

  server = [[GDNCServer alloc] testInit];
  [server testConnect: c];
  [server test: c observe: @"name" object: nil as: 1
    behavior: NSNotificationSuspensionBehaviorDrop];
  RELEASE(c);		/* Only kept by the server.	*/
  [pool drain];
  PASS(deallocated == 0, "the server keeps the client")
  [server testPost: @"name" object: nil];
  PASS(ended && during == 0, "a client is kept while it is sent a notification")
  PASS(deallocated == 1, "it is released later")
  END_SET("lifetime")
  return 0;
}
