/*
 * The declarations in a DTD are also in its tables, which are what frees
 * them.  Renaming, inserting or copying one left the tables as they were (or
 * crashed), and the strings of one were not moved with it from the string
 * dictionary of its document.  Found by fuzzing (Fuzzing/fuzz_xmledit.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

static NSXMLDocument *
document(void)
{
  return [[[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ENTITY e \"ent\"><!ELEMENT r (#PCDATA|s)*>"
    @"<!ATTLIST r k CDATA \"d\">]><r>x&e;</r>"
    options: 0 error: NULL] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLDocument		*other;
  NSXMLDTD		*dtd;
  NSXMLDTDNode		*d;
  NSXMLNode		*n;
  unsigned		i;

  pool = [NSAutoreleasePool new];
  doc = [document() retain];
  dtd = [doc DTD];
  [[dtd entityDeclarationForName: @"e"] setName: @"new"];
  PASS([dtd entityDeclarationForName: @"new"] != nil
    && [dtd entityDeclarationForName: @"e"] == nil,
    "an entity declaration can be renamed")
  [[dtd elementDeclarationForName: @"r"] setName: @"element"];
  PASS([dtd elementDeclarationForName: @"element"] != nil,
    "an element declaration can be renamed")
  [[dtd attributeDeclarationForName: @"k" elementName: @"r"] setName: @"z"];
  PASS([dtd attributeDeclarationForName: @"z" elementName: @"r"] != nil,
    "an attribute declaration can be renamed")
  PASS([[dtd XMLString] rangeOfString: @"<!ENTITY new \"ent\">"].length > 0,
    "the new name is written")
  [pool release];
  [doc release];

  pool = [NSAutoreleasePool new];
  doc = [document() retain];
  dtd = [doc DTD];
  d = [[[dtd entityDeclarationForName: @"e"] copy] autorelease];
  PASS_EXCEPTION([dtd addChild: d], NSInvalidArgumentException,
    "a second declaration of a name is refused")
  [d setName: @"f"];
  [dtd addChild: d];
  PASS([dtd entityDeclarationForName: @"f"] == d, "a copy can be inserted")
  PASS_EXCEPTION([d setName: @"e"], NSInvalidArgumentException,
    "and not renamed to one there is")
  PASS_EQUAL([d name], @"f", "which leaves its name")
  [pool release];
  [doc release];

  for (i = 0; i < 3; i++)
    {
      NSString	*s;

      pool = [NSAutoreleasePool new];
      doc = [document() retain];
      n = [[doc DTD] childAtIndex: i];
      s = [[n XMLString] copy];
      n = [n copy];
      [pool release];
      [doc release];
      PASS([s length] > 0 && [[n XMLString] isEqual: s],
	"a copy of declaration %u outlives its document", i)
      [n release];
      [s release];
    }

  pool = [NSAutoreleasePool new];
  doc = document();
  other = [[[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ENTITY z \"zed\">]><r/>" options: 0 error: NULL] retain];
  while ([[doc DTD] childCount] > 0)
    {
      n = [[doc DTD] childAtIndex: 0];
      [n detach];
      [[other DTD] addChild: n];
    }
  [pool release];
  PASS([[other DTD] childCount] == 4
    && [[other DTD] elementDeclarationForName: @"r"] != nil,
    "declarations can be moved to the DTD of another document")
  PASS([[other XMLString] rangeOfString: @"(#PCDATA | s)*"].length > 0,
    "with their contents")
  [other release];
  [other release];

  pool = [NSAutoreleasePool new];
  doc = document();
  d = [[[doc DTD] entityDeclarationForName: @"e"] retain];
  [d detach];
  n = [d nextNode];
  PASS([n rootDocument] == nil, "a detached declaration has no document")
  PASS([[d publicID] length] == 0, "nor a public identifier")
  [pool release];
  PASS_EQUAL([d name], @"e", "it outlives the one it was in")
  [d release];

  pool = [NSAutoreleasePool new];
  doc = document();
  d = [[doc DTD] elementDeclarationForName: @"r"];
  PASS([[d publicID] length] == 0 && [[d systemID] length] == 0,
    "an element declaration has no identifiers")
  [d setSystemID: @"x"];
  d = [NSXMLDTD predefinedEntityDeclarationForName: @"lt"];
  [d setName: @"changed"];
  PASS_EQUAL([d name], @"lt", "a predefined entity can not be renamed")
  [pool release];

  pool = [NSAutoreleasePool new];
  other = [[[NSXMLDocument alloc] initWithXMLString: @"<z/>"
    options: 0 error: NULL] retain];
  n = [document() rootElement];
  [[n childAtIndex: 1] setName: @"a"];
  [n detach];
  [[other rootElement] addChild: n];
  [pool release];
  PASS_EQUAL([[other rootElement] XMLString], @"<z><r>x&e;</r></z>",
    "an entity reference has no name to change, and can be moved")
  [other release];
  [other release];

  [arp release];
  return 0;
}
