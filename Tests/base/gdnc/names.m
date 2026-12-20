/* gdnc must forget the names and objects which are no longer observed:
 * it runs for long, and programs can use any number of them. */
#import "gdnc_test.h"

int
main(void)
{
  START_SET("names")
  GDNCServer	*server = [[GDNCServer alloc] testInit];
  TestClient	*c = AUTORELEASE([TestClient new]);
  int		i;

  [server testConnect: c];
  for (i = 0; i < 100; i++)
    {
      [server test: c
	   observe: [NSString stringWithFormat: @"name %d", i]
	    object: [NSString stringWithFormat: @"object %d", i]
		as: 1
	  behavior: NSNotificationSuspensionBehaviorDrop];
    }
  PASS([server testNames] == 200, "names and objects are known")
  [server removeObserver: 1 name: nil object: nil for: (id<GDNCClient>)c];
  PASS([server testNames] == 0, "they are forgotten with their last observer")

  [server test: c observe: @"name 1" object: nil as: 1
    behavior: NSNotificationSuspensionBehaviorDrop];
  [server test: c observe: @"name 1" object: nil as: 2
    behavior: NSNotificationSuspensionBehaviorDrop];
  [server removeObserver: 1 name: nil object: nil for: (id<GDNCClient>)c];
  [server testPost: @"name 1" object: nil];
  PASS_EQUAL([c text], @"2:name 1", "a name still observed is kept")
  END_SET("names")
  return 0;
}
