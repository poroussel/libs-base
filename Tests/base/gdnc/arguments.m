/* What a client sends instead of strings must be refused: the server keeps
 * it and uses it as a key, which fails later for the other clients. */
#import "gdnc_test.h"

int
main(void)
{
  START_SET("arguments")
  GDNCServer	*server = [[GDNCServer alloc] testInit];
  TestClient	*c = AUTORELEASE([TestClient new]);
  NSNumber	*n = [NSNumber numberWithInt: 1];

  [server testConnect: c];
  PASS_EXCEPTION([server test: c observe: n object: nil as: 1
    behavior: NSNotificationSuspensionBehaviorDrop],
    NSInvalidArgumentException, "a name must be a string")
  PASS_EXCEPTION([server test: c observe: @"name" object: n as: 1
    behavior: NSNotificationSuspensionBehaviorDrop],
    NSInvalidArgumentException, "an object must be a string")
  PASS_EXCEPTION([server addObserver: 1 selector: nil name: @"name" object: nil
    suspensionBehavior: NSNotificationSuspensionBehaviorDrop
    for: (id<GDNCClient>)c],
    NSInvalidArgumentException, "a selector is needed")
  PASS_EXCEPTION([server testPost: n object: nil],
    NSInvalidArgumentException, "the name posted must be a string")
  PASS_EXCEPTION([server postNotificationName: @"name" object: nil
    userInfo: (NSData*)n deliverImmediately: NO for: nil],
    NSInvalidArgumentException, "the user info must be data")
  PASS([server testNames] == 0, "nothing was kept")

  [server test: c observe: [NSMutableString stringWithString: @"name"]
    object: nil as: 2 behavior: NSNotificationSuspensionBehaviorDrop];
  [server testPost: @"name" object: nil];
  PASS_EQUAL([c text], @"2:name", "the server still works")
  END_SET("arguments")
  return 0;
}
