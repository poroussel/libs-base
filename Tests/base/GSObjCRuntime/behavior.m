/*
 * GSObjCAddClassBehavior() adds the methods of a class and of its
 * superclasses (those the receiver does not already inherit).  It must
 * stop at a root class, which has no superclass, instead of recursing
 * with Nil until the stack overflows.
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSObjCRuntime.h>
#import "Testing.h"

@interface BehaviorBase : NSObject
- (int) baseMethod;
@end
@implementation BehaviorBase
- (int) baseMethod { return 1; }
@end

@interface Behavior : BehaviorBase
- (int) behaviorMethod;
@end
@implementation Behavior
- (int) behaviorMethod { return 2; }
@end

/* A root class, and a subclass of it, used as behaviors for subclasses
 * of NSObject: their hierarchy never meets the receiver's.
 */
__attribute__((objc_root_class))
@interface Root
{
  Class	isa;
}
- (int) rootMethod;
@end
@implementation Root
- (int) rootMethod { return 3; }
@end

@interface RootChild : Root
- (int) rootChildMethod;
@end
@implementation RootChild
- (int) rootChildMethod { return 4; }
@end

@interface Target : NSObject
@end
@implementation Target
@end

@interface OtherTarget : NSObject
@end
@implementation OtherTarget
@end

@interface Target (Behaviors)
- (int) baseMethod;
- (int) behaviorMethod;
- (int) rootMethod;
@end
@interface OtherTarget (Behaviors)
- (int) rootMethod;
- (int) rootChildMethod;
@end

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  Target		*t = AUTORELEASE([Target new]);
  OtherTarget		*o = AUTORELEASE([OtherTarget new]);

  START_SET("NSObject behavior")

  GSObjCAddClassBehavior([Target class], [Behavior class]);
  PASS([t respondsToSelector: @selector(behaviorMethod)]
    && [t behaviorMethod] == 2, "the behavior's methods are added")
  PASS([t respondsToSelector: @selector(baseMethod)]
    && [t baseMethod] == 1, "its superclass's methods are added")

  END_SET("NSObject behavior")

  START_SET("root class behavior")

  GSObjCAddClassBehavior([Target class], objc_getClass("Root"));
  PASS([t respondsToSelector: @selector(rootMethod)]
    && [t rootMethod] == 3, "a root class can be added as a behavior")

  GSObjCAddClassBehavior([OtherTarget class], objc_getClass("RootChild"));
  PASS([o respondsToSelector: @selector(rootChildMethod)]
    && [o rootChildMethod] == 4
    && [o respondsToSelector: @selector(rootMethod)]
    && [o rootMethod] == 3,
    "a subclass of another root class adds the methods of both")

  END_SET("root class behavior")

  [arp release];
  return 0;
}
