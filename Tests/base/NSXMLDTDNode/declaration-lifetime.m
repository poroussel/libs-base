/*
 * A DTD holds its declarations in tables, which are what frees them,
 * as well as in its list of children.  Detaching a declaration, as the
 * NSXMLDTD does for those still in use when it is freed, only unlinked
 * it from the list: the DTD then freed it while the NSXMLDTDNode still
 * used it.  Found while testing a fix for a bug found by fuzzing
 * NSXMLDocument (Fuzzing/fuzz_xmldoc.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static NSString	*dtdString = @"<!DOCTYPE r [<!ENTITY e \"an entity\">"
  @"<!ELEMENT r (#PCDATA)><!ATTLIST r a CDATA \"default\">]>";

static NSXMLDocument *
document(void)
{
  return [[[NSXMLDocument alloc] initWithXMLString:
    [dtdString stringByAppendingString: @"<r>&e;</r>"]
    options: 0 error: NULL] autorelease];
}

static BOOL
usable(NSArray *decls)
{
  return [decls count] == 3
    && [[[decls objectAtIndex: 0] XMLString]
      isEqual: @"<!ENTITY e \"an entity\">"]
    && [[[decls objectAtIndex: 1] XMLString]
      isEqual: @"<!ELEMENT r (#PCDATA)>"]
    && [[[decls objectAtIndex: 2] XMLString]
      isEqual: @"<!ATTLIST r a CDATA \"default\">"];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLDTD		*dtd;
  NSXMLDTDNode		*decl;
  NSArray		*decls;

  pool = [NSAutoreleasePool new];
  doc = [document() retain];
  dtd = [[doc DTD] retain];
  decls = [[dtd children] retain];
  [pool release];
  [dtd release];
  PASS(usable(decls), "declarations outlive the NSXMLDTD");
  [doc release];
  PASS(usable(decls), "declarations outlive their document");
  [decls release];

  pool = [NSAutoreleasePool new];
  doc = document();
  decls = [[[doc DTD] children] retain];
  [pool release];
  PASS(usable(decls), "declarations outlive their autoreleased document");
  [decls release];

  pool = [NSAutoreleasePool new];
  doc = document();
  dtd = [doc DTD];
  decl = [[dtd entityDeclarationForName: @"e"] retain];
  [decl detach];
  PASS([decl parent] == nil && [dtd childCount] == 2
    && [dtd entityDeclarationForName: @"e"] == nil,
    "an entity declaration is detached");
  [decl release];
  decl = [[dtd elementDeclarationForName: @"r"] retain];
  [decl detach];
  PASS([dtd childCount] == 1 && [dtd elementDeclarationForName: @"r"] == nil,
    "an element declaration is detached");
  [decl release];
  decl = [[dtd attributeDeclarationForName: @"a" elementName: @"r"]
    retain];
  [decl detach];
  PASS([dtd childCount] == 0, "an attribute declaration is detached");
  PASS_EQUAL([doc XMLString], @"<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
    @"<!DOCTYPE r [\n]>\n<r>&e;</r>", "the document is output without them");
  [pool release];
  PASS_EQUAL([decl XMLString], @"<!ATTLIST r a CDATA \"default\">",
    "a detached declaration outlives its document");
  [decl release];
  PASS(YES, "the document is freed after detaching its declarations");

  pool = [NSAutoreleasePool new];
  doc = document();
  dtd = [doc DTD];
  decl = [dtd entityDeclarationForName: @"e"];
  [decl detach];
  [dtd addChild: decl];
  PASS([decl parent] == dtd && [dtd childCount] == 3,
    "a detached declaration is added back");
  [pool release];
  PASS(YES, "the document is freed after adding a declaration back");

  [arp release];
  return 0;
}
