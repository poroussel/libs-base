/*
 * A tree without a document gets a private one when a prefix is used that
 * nothing declares yet.  It was given to the object which needed it, and not
 * to the one for the top of the tree, which is what frees the nodes: they
 * were then used after the document was freed.  Found by fuzzing
 * (Fuzzing/fuzz_xmledit.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

#define	E(X)	[NSXMLNode elementWithName: X]

static NSXMLElement *
root(NSString *xml)
{
  NSXMLDocument	*doc;
  NSXMLElement	*e;

  doc = [[NSXMLDocument alloc] initWithXMLString: xml options: 0 error: NULL];
  e = [[[doc rootElement] retain] autorelease];
  [e detach];
  [doc release];
  return e;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLElement		*o;
  NSXMLElement		*e;
  NSXMLNode		*a;

  pool = [NSAutoreleasePool new];
  o = [E(@"a") retain];
  e = E(@"b");
  [o addChild: e];
  [e setName: @"q:y"];
  [pool release];
  PASS_EQUAL([o XMLString], @"<a><q:y></q:y></a>",
    "a child can be given a name with a prefix")
  [o addNamespace: [NSXMLNode namespaceWithName: @"q" stringValue: @"uri"]];
  PASS_EQUAL([[o childAtIndex: 0] URI], @"uri",
    "which can be declared afterwards")
  [o release];

  pool = [NSAutoreleasePool new];
  o = [E(@"a") retain];
  e = E(@"b");
  [o addChild: e];
  [e setURI: @"uri"];
  [pool release];
  PASS_EQUAL([[o childAtIndex: 0] URI], @"uri", "a child can be given a URI")
  [o release];

  pool = [NSAutoreleasePool new];
  o = [E(@"r") retain];
  e = E(@"e");
  [o addChild: e];
  [e addChild: [[e copy] autorelease]];
  [pool release];
  PASS_EQUAL([o XMLString], @"<r><e><e></e></e></r>",
    "a copy of an element can be inserted in the element")
  [o release];

  pool = [NSAutoreleasePool new];
  o = [E(@"r") retain];
  e = E(@"e");
  [o addChild: e];
  a = [[root(@"<x xmlns:q='w' q:a='1' b='2'/>") attributes] lastObject];
  [a detach];
  [e addAttribute: a];
  a = [[root(@"<x xmlns:q='w' q:a='1'/>") attributes] lastObject];
  [a detach];
  [e addAttribute: a];
  [pool release];
  PASS([[(NSXMLElement*)[o childAtIndex: 0] attributes] count] == 2,
    "attributes of other documents can be added to a child")

  pool = [NSAutoreleasePool new];
  e = [root(@"<z/>") retain];
  a = [[root(@"<x b='2'/>") attributes] lastObject];
  [a detach];
  [a setName: @"q:y"];
  [e addAttribute: a];
  [pool release];
  PASS_EQUAL([[[e attributes] lastObject] stringValue], @"2",
    "so can one renamed with an undeclared prefix")
  [e release];

  /* One which is there already is not added, and must stay usable. */
  a = [[[root(@"<x xmlns:q='w' q:a='3'/>") attributes] lastObject] retain];
  [a detach];
  pool = [NSAutoreleasePool new];
  [(NSXMLElement*)[o childAtIndex: 0] addAttribute: a];
  [pool release];
  [o release];
  PASS_EQUAL([a stringValue], @"3",
    "an attribute which was not added outlives the element")
  PASS([a parent] == nil, "and has no parent")
  [a release];

  [arp release];
  return 0;
}
