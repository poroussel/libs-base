/*
 * NSClassFromString(), NSSelectorFromString() and NSProtocolFromString()
 * converted the name to ASCII without looking at the result: for any other
 * name they went on with a buffer which was not terminated.
 */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Testing.h"
#import "ObjectTesting.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  unichar		u[] = { 0xc9, 't', 0xe9 };
  unichar		w[] = { 0x65e5, 0x672c, ':' };
  unichar		bad[] = { 'a', 0xd800, 'b' };
  NSString		*latin = [NSString stringWithCharacters: u length: 3];
  NSString		*wide = [NSString stringWithCharacters: w length: 3];
  NSString		*half = [NSString stringWithCharacters: bad length: 3];
  NSString		*longName;
  Class			c;

  PASS(NSClassFromString(latin) == Nil, "there is no class of that name")
  PASS(NSProtocolFromString(latin) == nil, "nor a protocol")
  c = objc_allocateClassPair([NSObject class], [latin UTF8String], 0);
  objc_registerClassPair(c);
  PASS(c != Nil && NSClassFromString(latin) == c,
    "a class whose name is not ASCII is found")
  PASS_EQUAL(NSStringFromClass(c), latin, "and has that name")

  PASS_EQUAL(NSStringFromSelector(NSSelectorFromString(latin)), latin,
    "a selector can have an accented name")
  PASS_EQUAL(NSStringFromSelector(NSSelectorFromString(wide)), wide,
    "or one outside of Latin-1")
  PASS(NSSelectorFromString(wide) == sel_registerName([wide UTF8String]),
    "which is in UTF-8")

  PASS_RUNS((void)NSSelectorFromString(half),
    "a name which is not valid UTF-16 does not raise")
  PASS(NSClassFromString(half) == Nil && NSProtocolFromString(half) == nil,
    "and names no class or protocol")

  longName = [@"" stringByPaddingToLength: 1000
			       withString: @"abc"
			  startingAtIndex: 0];
  PASS_EQUAL(NSStringFromSelector(NSSelectorFromString(longName)), longName,
    "a name can be long")
  PASS(NSClassFromString(@"NSString") == [NSString class]
    && NSProtocolFromString(@"NSCopying") == @protocol(NSCopying)
    && sel_isEqual(NSSelectorFromString(@"init"), @selector(init))
    && NSClassFromString(@"") == Nil, "and ASCII names work")

  [arp release];
  return 0;
}
