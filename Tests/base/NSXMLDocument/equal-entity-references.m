/*
 * Comparing nodes looked for attributes in nodes of any kind, and went
 * from a reference to an entity into its declaration, which has other
 * fields in their place.  Found by fuzzing NSXMLNode
 * (Fuzzing/fuzz_xmledit.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static NSXMLDocument *
document(NSString *body)
{
  NSString	*xml;

  xml = [@"<!DOCTYPE r [<!ENTITY e \"ent\"><!ENTITY f \"other\">]>"
    stringByAppendingString: body];
  return [[[NSXMLDocument alloc] initWithXMLString: xml
					   options: 0
					     error: NULL] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

  PASS([document(@"<r>x&e;y<s/></r>") isEqual: document(@"<r>x&e;y<s/></r>")],
    "documents with the same entity reference are equal");
  PASS(![document(@"<r>x&e;</r>") isEqual: document(@"<r>x&f;</r>")],
    "documents with different entity references are not");
  PASS([[document(@"<r/>") DTD] isEqual: [document(@"<r/>") DTD]],
    "DTDs can be compared");

  [arp release];
  return 0;
}
