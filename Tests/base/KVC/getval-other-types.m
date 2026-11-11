/*
 * GSObjCGetVal() (used by key-value coding to read a value through a
 * method or directly from an instance variable) has no conversion for
 * types such as char*, pointers, unions or SEL.  For those it may only
 * call a method which really returns an object; otherwise it must fall
 * back to -valueForUndefinedKey: (which raises by default), not return
 * a C pointer as an object or crash.
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSObjCRuntime.h>
#import "Testing.h"

typedef union {
  int	i;
  float	f;
} IntOrFloat;

@interface Thing : NSObject
{
@public
  char	*cstr;
  SEL	action;
  void	*ptr;
}
- (char*) cString;
- (IntOrFloat) number;
- (id) object;
@end

@implementation Thing
- (char*) cString
{
  return "a C string";
}
- (IntOrFloat) number
{
  IntOrFloat	u;

  u.i = 42;
  return u;
}
- (id) object
{
  return @"an object";
}
/* Claim that -object returns a pointer, so that GSObjCGetVal() finds
 * no conversion for its type and has to look at the method itself.
 */
- (NSMethodSignature*) methodSignatureForSelector: (SEL)aSelector
{
  if (sel_isEqual(aSelector, @selector(object)))
    {
      return [NSMethodSignature signatureWithObjCTypes: "^v@:"];
    }
  return [super methodSignatureForSelector: aSelector];
}
@end

static id
getVar(Thing *t, const char *name)
{
  const char	*type;
  unsigned int	size;
  int		offset;

  if (GSObjCFindVariable(t, name, &type, &size, &offset) == NO)
    {
      [NSException raise: NSGenericException format: @"no %s", name];
    }
  return GSObjCGetVal(t, name, 0, type, size, offset);
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  Thing			*t = [Thing new];

  t->cstr = "another C string";
  t->action = @selector(description);
  t->ptr = t;

  START_SET("methods")

  PASS_EXCEPTION(GSObjCGetVal(t, "cString", @selector(cString), 0, 0, 0),
    NSUndefinedKeyException,
    "a method returning char* is not taken as returning an object")
  PASS_EXCEPTION(GSObjCGetVal(t, "number", @selector(number), 0, 0, 0),
    NSUndefinedKeyException,
    "a method returning a union is not taken as returning an object")
  PASS_EQUAL(GSObjCGetVal(t, "object", @selector(object), 0, 0, 0),
    @"an object", "a method which does return an object is called")

  END_SET("methods")

  START_SET("instance variables")

  PASS_EXCEPTION(getVar(t, "cstr"), NSUndefinedKeyException,
    "a char* variable is refused")
  PASS_EXCEPTION(getVar(t, "action"), NSUndefinedKeyException,
    "a SEL variable is refused")
  PASS_EXCEPTION(getVar(t, "ptr"), NSUndefinedKeyException,
    "a pointer variable is refused")

  END_SET("instance variables")

  [t release];
  [arp release];
  return 0;
}
