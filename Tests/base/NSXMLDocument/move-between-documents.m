/*
 * A detached node keeps the string dictionary of the document it was
 * parsed in.  Its strings have to leave it when the node joins another
 * document, or they are freed twice.  Found by fuzzing NSXMLNode
 * (Fuzzing/fuzz_xmledit.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

static NSXMLDocument *
document(NSString *xml)
{
  return [[[NSXMLDocument alloc] initWithXMLString: xml
					   options: 0
					     error: NULL] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLElement		*e;
  NSXMLElement		*o;
  NSXMLNode		*a;

  pool = [NSAutoreleasePool new];
  doc = [document(@"<z/>") retain];
  e = [document(@"<r><el at=\"v\">text<!--c--></el></r>") rootElement];
  [e detach];
  [doc setRootElement: e];
  [pool release];
  PASS_EQUAL([[doc rootElement] XMLString],
    @"<r><el at=\"v\">text<!--c--></el></r>",
    "an element becomes the root of another document");
  [doc release];

  pool = [NSAutoreleasePool new];
  doc = [document(@"<z/>") retain];
  e = [document(@"<q:r xmlns:q=\"w\" q:a=\"1\"><q:y/></q:r>") rootElement];
  [e detach];
  [doc setRootElement: e];
  [pool release];
  PASS_EQUAL([[doc rootElement] XMLString],
    @"<q:r xmlns:q=\"w\" q:a=\"1\"><q:y></q:y></q:r>",
    "so does one which declares a namespace");
  [doc release];

  pool = [NSAutoreleasePool new];
  o = [[NSXMLNode elementWithName: @"o"] retain];
  e = [document(@"<r at=\"v\"/>") rootElement];
  a = [[e attributes] lastObject];
  [a detach];
  [o addAttribute: a];
  [pool release];
  PASS_EQUAL([o XMLString], @"<o at=\"v\"></o>",
    "an attribute is added to an element without a document");
  [o release];

  pool = [NSAutoreleasePool new];
  doc = [document(@"<z/>") retain];
  e = [document(@"<r at=\"v\"/>") rootElement];
  a = [[e attributes] lastObject];
  [a detach];
  [[doc rootElement] addAttribute: a];
  [pool release];
  PASS_EQUAL([[doc rootElement] XMLString], @"<z at=\"v\"></z>",
    "an attribute is added to an element of another document");
  [doc release];

  pool = [NSAutoreleasePool new];
  o = [[NSXMLNode elementWithName: @"o"] retain];
  e = [document(@"<r xmlns:q=\"w\" q:at=\"v\"/>") rootElement];
  a = [[e attributes] lastObject];
  [a detach];
  [o addAttribute: a];
  [pool release];
  PASS_EQUAL([o XMLString], @"<o xmlns:q=\"w\" q:at=\"v\"></o>",
    "so is an attribute in a namespace");
  [o release];

  pool = [NSAutoreleasePool new];
  doc = [document(@"<z/>") retain];
  e = [document(@"<r at=\"v\">text<!--c--><?p d?><![CDATA[x]]></r>")
    rootElement];
  [e detach];
  [document(@"<y/>") setRootElement: e];
  [e detach];
  [[doc rootElement] addChild: e];
  [pool release];
  PASS_EQUAL([[doc rootElement] XMLString],
    @"<z><r at=\"v\">text<!--c--><?p d?><![CDATA[x]]></r></z>",
    "an element can be moved twice");
  [doc release];

  [arp release];
  return 0;
}
