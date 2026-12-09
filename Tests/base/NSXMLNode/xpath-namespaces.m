/*
 * The namespace nodes that an XPath query selects (namespace:: axis)
 * are copies, which libxml2 frees with the node set.  NSXMLNode wrapped
 * those copies, and used and freed them after the set was freed.  Found
 * by fuzzing NSXMLDocument (Fuzzing/fuzz_xmldoc.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSArray		*nodes;
  NSError		*error = nil;
  NSXMLNode		*ns = nil;
  NSUInteger		i;

  pool = [NSAutoreleasePool new];
  doc = [[[NSXMLDocument alloc] initWithXMLString:
    @"<r xmlns:p=\"urn:p\"><c/></r>" options: 0 error: NULL] autorelease];
  nodes = [doc nodesForXPath: @"/r/c/namespace::*" error: &error];
  PASS(nodes != nil && error == nil, "the namespace axis can be queried");
  PASS([nodes count] > 0, "it selects namespaces");
  for (i = 0; i < [nodes count]; i++)
    {
      NSXMLNode	*n = [nodes objectAtIndex: i];

      PASS([n kind] == NSXMLNamespaceKind, "node %u is a namespace",
	(unsigned)i);
      if ([[n name] isEqual: @"p"])
	ns = [n retain];
    }
  PASS_EQUAL([ns stringValue], @"urn:p", "the declared namespace is selected");
  PASS_EQUAL([ns XMLString], @"xmlns:p=\"urn:p\"",
    "the declared namespace is output");
  nodes = [doc nodesForXPath: @"//namespace::*" error: NULL];
  PASS([nodes count] >= 2, "the namespaces of every element are selected");
  [pool release];
  PASS_EQUAL([ns stringValue], @"urn:p",
    "a selected namespace outlives its document");
  [ns release];
  PASS(YES, "the namespaces and the document are freed");

  [arp release];
  return 0;
}
