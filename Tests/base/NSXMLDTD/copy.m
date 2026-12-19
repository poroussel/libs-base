/*
 * -copy of an NSXMLDTD crashed, then gave nil, as xmlCopyNode() does not
 * copy a DTD.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLDTD		*dtd;
  NSXMLDTD		*copy;
  NSString		*xml;
  NSError		*error = nil;

  pool = [NSAutoreleasePool new];
  doc = [[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ENTITY e \"ent\"><!ELEMENT r (#PCDATA)>"
    @"<!ATTLIST r k CDATA #REQUIRED><!--c-->]><r>x&e;</r>"
    options: 0 error: NULL];
  dtd = [doc DTD];
  xml = [[dtd XMLString] copy];
  copy = [dtd copy];
  PASS([copy isKindOfClass: [NSXMLDTD class]] && copy != dtd,
    "a DTD can be copied")
  PASS([copy parent] == nil && [copy rootDocument] == nil,
    "the copy is in no document")
  [copy removeChildAtIndex: 0];
  PASS([dtd childCount] == 4 && [copy childCount] == 3,
    "changing the copy leaves the original alone")
  [copy release];
  copy = [dtd copy];
  [doc release];
  [pool release];

  PASS_EQUAL([copy XMLString], xml,
    "a copy has the same declarations, and outlives the document")
  PASS_EQUAL([copy name], @"r", "and the same name")
  PASS([copy entityDeclarationForName: @"e"] != nil
    && [copy attributeDeclarationForName: @"k" elementName: @"r"] != nil,
    "its declarations can be found")

  doc = [[NSXMLDocument alloc] initWithXMLString: @"<r>x</r>"
					 options: 0
					   error: NULL];
  [doc setDTD: copy];
  [copy release];
  PASS([doc validateAndReturnError: &error] == NO,
    "a document using the copy needs the required attribute")
  [[doc rootElement] addAttribute:
    [NSXMLNode attributeWithName: @"k" stringValue: @"v"]];
  PASS([doc validateAndReturnError: &error] == YES, "and is valid with it")
  [doc release];

  pool = [NSAutoreleasePool new];
  doc = [[[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ATTLIST r k CDATA #IMPLIED><!ELEMENT r ANY>]><r/>"
    options: 0 error: NULL] autorelease];
  copy = [[doc DTD] copy];
  PASS([copy childCount] == 2,
    "attributes can be declared before their element")
  [copy release];
  [pool release];

  copy = [[[[NSXMLDTD alloc] init] autorelease] copy];
  PASS(copy != nil && [copy childCount] == 0, "an empty DTD can be copied")
  [copy release];
  [xml release];

  [arp release];
  return 0;
}
