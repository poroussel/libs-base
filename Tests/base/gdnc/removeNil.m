/* Removing the observers for a name, with no observer given, must remove
 * them, but not those of the other programs. */
#import "gdnc_test.h"

int
main(void)
{
  START_SET("removeNil")
  GDNCServer	*server = [[GDNCServer alloc] testInit];
  TestClient	*a = AUTORELEASE([TestClient new]);
  TestClient	*b = AUTORELEASE([TestClient new]);
  TestClient	*c;
  int		i;

  [server testConnect: a];
  [server testConnect: b];
  for (i = 0; i < 2; i++)
    {
      c = i ? b : a;
      [server test: c observe: @"n" object: nil as: 1
	behavior: NSNotificationSuspensionBehaviorDrop];
      [server test: c observe: nil object: @"o" as: 2
	behavior: NSNotificationSuspensionBehaviorDrop];
      [server test: c observe: @"m" object: @"p" as: 3
	behavior: NSNotificationSuspensionBehaviorDrop];
    }

  [server removeObserver: 0 name: @"n" object: nil for: (id<GDNCClient>)a];
  [server testPost: @"n" object: nil];
  PASS_EQUAL([a text], @"", "the observers for a name are removed")
  PASS_EQUAL([b text], @"1:n", "not those of another client")

  [server removeObserver: 0 name: nil object: @"o" for: (id<GDNCClient>)a];
  [server testPost: @"x" object: @"o"];
  PASS_EQUAL([a text], @"", "the observers for an object are removed")
  PASS_EQUAL([b text], @"2:x", "not those of another client for it")

  [server removeObserver: 0 name: @"m" object: @"p" for: (id<GDNCClient>)a];
  [server testPost: @"m" object: @"p"];
  PASS_EQUAL([a text], @"", "those for a name and object are removed")
  PASS_EQUAL([b text], @"3:m", "not those of another client for them")

  [server removeObserver: 0 name: nil object: nil for: (id<GDNCClient>)b];
  PASS([server testNames] == 0, "all the observers of a client are removed")
  END_SET("removeNil")
  return 0;
}
