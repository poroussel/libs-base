/* What a suspended client gets, and when. */
#import "gdnc_test.h"

int
main(void)
{
  START_SET("suspended")
  GDNCServer	*server = [[GDNCServer alloc] testInit];
  TestClient	*c = AUTORELEASE([TestClient new]);

  [server testConnect: c];
  [server test: c observe: @"drop" object: nil as: 1
    behavior: NSNotificationSuspensionBehaviorDrop];
  [server test: c observe: @"last" object: nil as: 2
    behavior: NSNotificationSuspensionBehaviorCoalesce];
  [server test: c observe: @"hold" object: nil as: 3
    behavior: NSNotificationSuspensionBehaviorHold];
  [server test: c observe: @"now" object: nil as: 4
    behavior: NSNotificationSuspensionBehaviorDeliverImmediately];

  [server setSuspended: YES for: (id<GDNCClient>)c];
  [server testPost: @"drop" object: nil];
  [server testPost: @"last" object: nil];
  [server testPost: @"last" object: nil];
  [server testPost: @"hold" object: nil];
  [server testPost: @"hold" object: nil];
  PASS_EQUAL([c text], @"", "nothing is sent to a suspended client")
  [server setSuspended: NO for: (id<GDNCClient>)c];
  PASS_EQUAL([c text], @"2:last 3:hold 3:hold",
    "what was queued is sent when it is resumed")

  [server setSuspended: YES for: (id<GDNCClient>)c];
  [server testPost: @"hold" object: nil];
  [server testPost: @"now" object: nil];
  PASS_EQUAL([c text], @"3:hold 4:now",
    "NSNotificationSuspensionBehaviorDeliverImmediately sends what is queued")
  [server testPost: @"hold" object: nil];
  PASS_EQUAL([c text], @"", "the client is still suspended")
  END_SET("suspended")
  return 0;
}
