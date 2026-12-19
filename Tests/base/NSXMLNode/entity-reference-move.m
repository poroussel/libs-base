/*
 * The name of an entity reference stayed in the dictionary of the document
 * it was in when a tree containing it was moved to another one, and was then
 * given to free().
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

static NSXMLDocument *
document(NSString *xml)
{
  return [[NSXMLDocument alloc] initWithXMLString: xml options: 0 error: NULL];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];
  NSXMLDocument		*first;
  NSXMLDocument		*second;
  NSXMLDocument		*third;
  NSXMLNode		*ref;
  NSXMLElement		*a;

  first = document(@"<!DOCTYPE r [<!ENTITY e \"ent\">]><r>x&e;</r>");
  second = document(@"<a/>");
  third = document(@"<z/>");

  /* Moved alone, and then in an element. */
  ref = [[[[first rootElement] childAtIndex: 1] retain] autorelease];
  [ref detach];
  a = [[[second rootElement] retain] autorelease];
  [a addChild: ref];
  [a detach];
  [[third rootElement] addChild: a];
  [first release];
  [second release];
  [pool release];

  PASS_EQUAL([[third rootElement] XMLString], @"<z><a>&e;</a></z>",
    "an entity reference can be moved twice")
  [third release];
  PASS(YES, "and be freed with its last document")

  [arp release];
  return 0;
}
