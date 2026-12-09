/*
 * GSXMLNode wraps libxml2 nodes of every kind, but -attributes,
 * -firstAttribute, -objectForKey:, -propertiesAsDictionary...,
 * -namespace and -namespaceDefinitions read the fields of an element
 * whatever the node: on an entity declaration (the child of an entity
 * reference when entities are not substituted) they follow its string
 * and length fields as pointers.  And GSXPathNodeSet -nodeAtIndex:
 * wrapped the namespace nodes that the namespace axis selects, which
 * are xmlNs structures, as GSXMLNode.  Found by fuzzing GSXMLParser and
 * GSXPathContext (Fuzzing/fuzz_gsxml.m).
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSXML.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSData		*data;
  GSXMLParser		*parser;
  GSXMLNode		*root;
  GSXMLNode		*ref;
  GSXMLNode		*decl;
  GSXPathContext	*ctx;
  GSXPathNodeSet	*set;
  NSUInteger		i;
  BOOL			found;

  START_SET("GSXML node kinds")
  if (![GSXMLParser class])
    SKIP("built without libxml2")

  /* An entity long enough that its fields are not small numbers. */
  data = [@"<!DOCTYPE r [<!ENTITY e \"a replacement text of some length\">]>"
    @"<r a=\"1\">&e;</r>" dataUsingEncoding: NSUTF8StringEncoding];
  parser = [GSXMLParser parserWithData: data];
  [parser substituteEntities: NO];
  PASS([parser parse], "a document with an entity reference is parsed");
  root = [[parser document] root];
  PASS_EQUAL([[root attributes] objectForKey: @"a"], @"1",
    "an element has its attributes");
  ref = [root firstChild];
  PASS(ref != nil
    && [[ref typeDescription] isEqual: @"XML_ENTITY_REF_NODE"],
    "the child of the element is an entity reference");
  decl = [ref firstChild];
  PASS(decl != nil
    && [[decl typeDescription] isEqual: @"XML_ENTITY_DECL"],
    "the child of the reference is the entity declaration");
  PASS([[decl attributes] count] == 0,
    "an entity declaration has no attributes");
  PASS([decl firstAttribute] == nil,
    "an entity declaration has no first attribute");
  PASS([decl objectForKey: @"a"] == nil,
    "an entity declaration has no attribute value");
  PASS([[decl propertiesAsDictionaryWithKeyTransformationSel: NULL] count]
    == 0, "an entity declaration has no properties");
  PASS([decl namespace] == nil,
    "an entity declaration has no namespace");
  PASS([decl namespaceDefinitions] == nil,
    "an entity declaration has no namespace definitions");
  PASS([ref namespace] == nil && [[ref attributes] count] == 0,
    "an entity reference has no namespace or attributes");

  data = [@"<r xmlns:p=\"urn:p\"><c/></r>"
    dataUsingEncoding: NSUTF8StringEncoding];
  parser = [GSXMLParser parserWithData: data];
  PASS([parser parse], "a document with a namespace is parsed");
  ctx = [[[GSXPathContext alloc] initWithDocument: [parser document]]
    autorelease];
  set = (GSXPathNodeSet*)[ctx evaluateExpression: @"/r/c/namespace::*"];
  PASS([set isKindOfClass: [GSXPathNodeSet class]] && [set count] == 2,
    "the namespace axis selects the xml and the declared namespaces");
  found = NO;
  for (i = 0; i < [set count]; i++)
    {
      id	n = [set nodeAtIndex: i];

      PASS([n isKindOfClass: [GSXMLNamespace class]],
	"namespace node %u is a GSXMLNamespace", (unsigned)i);
      if ([n isKindOfClass: [GSXMLNamespace class]])
	{
	  PASS([n next] == nil,
	    "namespace node %u has no next namespace", (unsigned)i);
	  if ([[n prefix] isEqual: @"p"] && [[n href] isEqual: @"urn:p"])
	    found = YES;
	}
    }
  PASS(found, "the declared namespace is selected with its prefix and href");
  END_SET("GSXML node kinds")

  [arp release];
  return 0;
}
