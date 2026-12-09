/*
 * NSXMLDocument does not substitute entities when it parses, so a
 * reference to an entity of the internal DTD subset stays a libxml2
 * entity reference node, whose children are the declaration of the
 * entity in the DTD rather than nodes of its own.  NSXMLNode had no
 * kind for such a node (-children raised, adding nil to the array), and
 * moving the element that holds it to the private document of a
 * detached node (as freeing the document does) moved the declarations
 * of the DTD too, so that freeing the DTD freed strings it did not own.
 * Found by fuzzing NSXMLDocument (Fuzzing/fuzz_xmldoc.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static NSXMLDocument *
document(void)
{
  return [[[NSXMLDocument alloc] initWithXMLString:
    @"<!DOCTYPE r [<!ENTITY e \"value\">]><r>a&e;b</r>"
    options: 0 error: NULL] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSAutoreleasePool	*pool;
  NSXMLDocument		*doc;
  NSXMLElement		*root;
  NSXMLNode		*ref;
  NSArray		*children;

  pool = [NSAutoreleasePool new];
  doc = document();
  PASS(doc != nil, "a document with an entity reference is parsed");
  root = [doc rootElement];
  children = [root children];
  PASS([children count] == 3, "the reference is one of three children");
  ref = [children lastObject] == nil ? nil : [children objectAtIndex: 1];
  PASS([ref kind] == NSXMLTextKind, "the reference is text");
  PASS_EQUAL([ref XMLString], @"&e;", "the reference is output as such");
  PASS_EQUAL([ref stringValue], @"value", "its value is the entity's");
  PASS([ref childCount] == 0 && [ref children] == nil,
    "the reference has no children");
  PASS_EQUAL([root stringValue], @"avalueb",
    "the value of the element includes the entity's");
  [pool release];
  PASS(YES, "the document and its nodes are freed");

  pool = [NSAutoreleasePool new];
  doc = document();
  root = [[doc rootElement] retain];
  [root detach];
  [pool release];
  PASS_EQUAL([root XMLString], @"<r>a&e;b</r>",
    "a detached element holding a reference outlives the document");
  [root release];

  pool = [NSAutoreleasePool new];
  doc = document();
  ref = [[[[doc rootElement] children] objectAtIndex: 1] retain];
  [ref detach];
  PASS_EQUAL([[doc rootElement] XMLString], @"<r>ab</r>",
    "a reference is detached");
  [pool release];
  PASS_EQUAL([ref XMLString], @"&e;",
    "a detached reference outlives the document");
  [ref release];

  pool = [NSAutoreleasePool new];
  doc = document();
  root = [doc rootElement];
  ref = [[root children] objectAtIndex: 1];
  [ref setStringValue: @"x"];
  PASS([ref kind] == NSXMLTextKind && [ref parent] == root,
    "a reference given a value is text in the same place");
  PASS_EQUAL([root XMLString], @"<r>axb</r>",
    "a reference given a value is replaced by it");
  PASS_EQUAL([[[doc copy] autorelease] XMLString], [doc XMLString],
    "a document is copied");
  [pool release];
  PASS(YES, "the document is freed after setting a value");

  [arp release];
  return 0;
}
