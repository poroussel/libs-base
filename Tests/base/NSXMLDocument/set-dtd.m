#import "Testing.h"
#import "ObjectTesting.h"
#import "GNUstepBase/GSConfig.h"
#import <Foundation/NSAutoreleasePool.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import <Foundation/NSXMLDocument.h>
#import <Foundation/NSXMLDTD.h>
#import <Foundation/NSXMLDTDNode.h>
#import <Foundation/NSXMLElement.h>
#import <Foundation/NSXMLNode.h>

/* -setDTD: always raised, leaving the document with a pointer to a DTD it
 * did not own.  The references to entities kept pointing into a DTD that
 * was detached, and freed.
 */

#define	DECLS	@"<!ENTITY e \"an entity\">\n" \
  @"<!ELEMENT r (#PCDATA)>\n<!ATTLIST r a CDATA #REQUIRED>\n"
#define	DOCTYPE	@"<!DOCTYPE r [\n" DECLS @"]>"

static NSXMLDocument *
document(NSString *xml)
{
  return AUTORELEASE([[NSXMLDocument alloc] initWithXMLString: xml
						      options: 0
							error: NULL]);
}

int
main(int argc, char **argv)
{
  ENTER_POOL
  NSAutoreleasePool	*pool;
  NSXMLDocument		*source;
  NSXMLDocument		*doc;
  NSXMLDTD		*dtd;

  START_SET("NSXMLDocument -setDTD:")

#if	!GS_USE_LIBXML
  SKIP("library built without libxml2")
#endif

  // The DTD of another document, which is freed first.
  doc = document(@"<!--c--><r a=\"1\">x</r>");
  pool = [NSAutoreleasePool new];
  source = document(DOCTYPE @"<r a=\"2\">y&e;</r>");
  PASS_RUNS([doc setDTD: [source DTD]], "-setDTD: accepts a DTD")
  PASS([[source DTD] childCount] == 3, "the other document keeps its DTD")
  [pool release];
  PASS([doc childCount] == 3 && [[doc childAtIndex: 1] kind] == NSXMLDTDKind
    && [doc childAtIndex: 1] == [doc DTD],
    "the DTD is a child, before the root element")
  PASS_EQUAL([[doc DTD] XMLString], DOCTYPE, "the DTD is the one set")
  PASS([[doc DTD] parent] == doc, "its parent is the document")
  PASS_EQUAL([[[doc DTD] entityDeclarationForName: @"e"] XMLString],
    @"<!ENTITY e \"an entity\">", "its entities are declared")
  PASS([doc validateAndReturnError: NULL] == YES, "a valid document")
  [[doc rootElement] removeAttributeForName: @"a"];
  PASS([doc validateAndReturnError: NULL] == NO,
    "a required attribute is missed")

  // A detached DTD, which replaces one.
  pool = [NSAutoreleasePool new];
  source = document(@"<!DOCTYPE r [<!ENTITY e 'other'>]><r/>");
  dtd = RETAIN([source DTD]);
  [dtd detach];
  [pool release];
  doc = document(DOCTYPE @"<r a=\"&e;\">x&e;y</r>");
  pool = [NSAutoreleasePool new];
  [[[doc rootElement] children] count];
  [doc setDTD: dtd];
  [pool release];
  RELEASE(dtd);
  PASS([doc childCount] == 2, "the old DTD is removed")
  PASS_EQUAL([[[doc DTD] entityDeclarationForName: @"e"] XMLString],
    @"<!ENTITY e \"other\">", "the entities are those of the new DTD")
  PASS([[doc nodesForXPath: @"//text()" error: NULL] count] > 0,
    "references can be walked after the DTD is replaced")
  PASS([[doc XMLString] hasSuffix: @"<r a=\"&e;\">x&e;y</r>"],
    "references are kept")

  // Setting the same one, and none.
  dtd = [doc DTD];
  [doc setDTD: dtd];
  PASS([doc DTD] == dtd, "setting the DTD of the document changes nothing")
  pool = [NSAutoreleasePool new];
  [doc setDTD: nil];
  [pool release];
  PASS([doc DTD] == nil && [doc childCount] == 1, "nil removes the DTD")
  PASS([[doc nodesForXPath: @"//text()" error: NULL] count] > 0,
    "references can be walked after the DTD is removed")

  // A DTD made by hand, in a document without a root element.
  doc = AUTORELEASE([[NSXMLDocument alloc] init]);
  dtd = AUTORELEASE([[NSXMLDTD alloc] init]);
  [dtd setName: @"r"];
  [dtd setSystemID: @"r.dtd"];
  [doc setDTD: dtd];
  [doc addChild: [NSXMLNode elementWithName: @"r"]];
  PASS_EQUAL([[doc DTD] systemID], @"r.dtd", "the system ID is set")
  PASS([[doc childAtIndex: 0] kind] == NSXMLDTDKind
    && [[doc childAtIndex: 1] kind] == NSXMLElementKind,
    "a root element is added after the DTD")

  END_SET("NSXMLDocument -setDTD:")
  LEAVE_POOL
  return 0;
}
