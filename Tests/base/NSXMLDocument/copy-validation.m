/*
 * The copy of a document with a DTD was valid without its required
 * attributes: xmlCopyDoc() does not give the element declarations their
 * lists of attributes.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSXMLDocument		*doc;
  NSXMLDocument		*copy;
  NSError		*error = nil;

  doc = [[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ATTLIST r k CDATA #REQUIRED><!ELEMENT r ANY>]><r/>"
    options: 0 error: NULL];
  copy = [doc copy];
  PASS_EQUAL([copy XMLString], [doc XMLString], "a copy has the same DTD")
  PASS([doc validateAndReturnError: &error] == NO,
    "a required attribute is missing")
  [doc release];
  PASS([copy validateAndReturnError: &error] == NO,
    "it is missing in the copy too")
  [[copy rootElement] addAttribute:
    [NSXMLNode attributeWithName: @"k" stringValue: @"v"]];
  PASS([copy validateAndReturnError: &error] == YES,
    "the copy is valid with it")
  [copy release];

  [arp release];
  return 0;
}
