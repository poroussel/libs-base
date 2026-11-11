/*
 * -setValue:forKey: for an instance variable or setter of a structure
 * type (other than NSPoint, NSRange, NSRect and NSSize) copies the value
 * with -getValue:, which writes as many bytes as the value holds.  A
 * value of another type must be refused, not written past the variable
 * (or past the stack buffer used to call the setter).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

typedef struct {
  int	a;
} Small;

typedef struct {
  int	b;
} SameLayout;

#define	GUARDS	8

@interface Holder : NSObject
{
@public
  Small		small;
  int		guard[GUARDS];
  Small		viaSetter;
  int		setterCalls;
}
- (void) setSetterSmall: (Small)s;
@end

@implementation Holder
- (void) setSetterSmall: (Small)s
{
  viaSetter = s;
  setterCalls++;
}
@end

static BOOL
guardsIntact(Holder *h)
{
  int	i;

  for (i = 0; i < GUARDS; i++)
    {
      if (h->guard[i] != 1000 + i)
	{
	  return NO;
	}
    }
  return YES;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  Holder		*h = [Holder new];
  NSValue		*rect;
  NSValue		*good;
  NSValue		*same;
  Small			s = { 7 };
  SameLayout		l = { 9 };
  int			i;

  for (i = 0; i < GUARDS; i++)
    {
      h->guard[i] = 1000 + i;
    }
  rect = [NSValue valueWithRect: NSMakeRect(1, 2, 3, 4)];
  good = [NSValue valueWithBytes: &s objCType: @encode(Small)];
  same = [NSValue valueWithBytes: &l objCType: @encode(SameLayout)];

  START_SET("instance variable")

  PASS_EXCEPTION([h setValue: rect forKey: @"small"],
    NSInvalidArgumentException, "a larger structure value is refused")
  PASS(guardsIntact(h), "the following variables are not overwritten")
  PASS_EXCEPTION([h setValue: [NSNumber numberWithDouble: 1.5]
		       forKey: @"small"],
    NSInvalidArgumentException, "a number is refused")
  PASS(guardsIntact(h), "the following variables are still intact")
  PASS_EXCEPTION([h setValue: @"text" forKey: @"small"],
    NSInvalidArgumentException, "an object which is not a value is refused")
  PASS(guardsIntact(h) && h->small.a == 0, "nothing was written")

  [h setValue: good forKey: @"small"];
  PASS(h->small.a == 7 && guardsIntact(h), "a value of the right type is set")
  [h setValue: same forKey: @"small"];
  PASS(h->small.a == 9 && guardsIntact(h),
    "a value of another structure with the same layout is set")
  s.a = 0;
  [[h valueForKey: @"small"] getValue: &s];
  PASS(s.a == 9, "the variable can be read back")

  END_SET("instance variable")

  START_SET("setter")

  PASS_EXCEPTION([h setValue: rect forKey: @"setterSmall"],
    NSInvalidArgumentException, "a larger structure value is refused")
  PASS(h->setterCalls == 0, "the setter is not called")
  [h setValue: good forKey: @"setterSmall"];
  PASS(h->setterCalls == 1 && h->viaSetter.a == 7,
    "a value of the right type is passed to the setter")

  END_SET("setter")

  [h release];
  [arp release];
  return 0;
}
