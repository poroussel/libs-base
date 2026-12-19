/*
 * The namespace of a prefix that nothing declares is kept by the private
 * document of the element.  -setRootElement: freed that document with the
 * namespace, which the element went on using.  Found by fuzzing NSXMLNode
 * (Fuzzing/fuzz_xmledit.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSXMLDocument		*doc;
  NSXMLElement		*e;

  e = [NSXMLNode elementWithName: @"prefix:b"];
  [e addChild: [NSXMLNode elementWithName: @"prefix:c"]];
  doc = [NSXMLDocument documentWithRootElement: e];
  PASS_EQUAL([[doc rootElement] XMLString],
    @"<prefix:b><prefix:c></prefix:c></prefix:b>",
    "a root element keeps its undeclared prefix");
  [e addNamespace: [NSXMLNode namespaceWithName: @"prefix"
				    stringValue: @"uri"]];
  PASS_EQUAL([e URI], @"uri", "the prefix can be declared afterwards");
  PASS_EQUAL([[e childAtIndex: 0] URI], @"uri", "also for its children");

  [arp release];
  return 0;
}
