/*
 * A node outliving its document is detached into a private document.
 * That document had no string dictionary, and the strings of the node
 * were moved out of the dictionary of the old one, except those of the
 * declarations in a DTD: freeing a DTD after its parsed document (as
 * happens when both are autoreleased) freed strings that the freed
 * dictionary had owned.  Found by fuzzing NSXMLDocument
 * (Fuzzing/fuzz_xmldoc.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static NSXMLDocument *
document(void)
{
  return [[[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ENTITY e \"an entity\">"
    @"<!ELEMENT r (#PCDATA)><!ATTLIST r a CDATA \"default\">]>"
    @"<r>&e;</r>" options: 0 error: NULL] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLDTD		*dtd;

  pool = [NSAutoreleasePool new];
  doc = document();
  dtd = [doc DTD];
  PASS(dtd != nil && [dtd childCount] == 3, "the DTD has three declarations");
  [pool release];
  PASS(YES, "a DTD is freed after its document");

  pool = [NSAutoreleasePool new];
  doc = document();
  PASS([[doc nextNode] kind] == NSXMLDTDKind, "the document can be walked");
  [[[doc rootElement] children] count];
  [pool release];
  PASS(YES, "a DTD is freed after its document and its element");

  pool = [NSAutoreleasePool new];
  doc = document();
  dtd = [[doc DTD] retain];
  [pool release];
  PASS([dtd childCount] == 3, "a DTD outlives its document");
  [dtd release];

  pool = [NSAutoreleasePool new];
  doc = document();
  dtd = [[doc DTD] retain];
  [dtd detach];
  PASS([doc DTD] == nil, "a DTD is detached");
  [pool release];
  PASS_EQUAL([dtd XMLString], @"<!DOCTYPE r [\n"
    @"<!ENTITY e \"an entity\">\n<!ELEMENT r (#PCDATA)>\n"
    @"<!ATTLIST r a CDATA \"default\">\n]>",
    "a detached DTD outlives its document");
  [dtd release];

  [arp release];
  return 0;
}
