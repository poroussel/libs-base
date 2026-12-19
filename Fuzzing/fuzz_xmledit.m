/* Editing an NSXMLDocument: sequences of insertions, moves between
 * documents, copies, detaches and changes, with the objects released in
 * any order.  Errors are found by AddressSanitizer.  With FUZZ_TRACE set
 * in the environment, the operations are printed.
 *
 * Not done, as misuse: inserting a node in itself or below itself, adding
 * an attribute or a namespace that is not one, detaching a document; and
 * copying declarations and DTDs, which is known to crash.
 */
#include "fuzz_ops.h"
#include <objc/runtime.h>
#define	SLOTS 8
#define	KIND(X) ([(NSXMLNode*)(X) kind])
static NSString *docs[] = {
  @"<a xmlns='u' xmlns:p='v'><p:b p:c='1'>t<!--c--></p:b><d>&lt;</d></a>",
  @"<!DOCTYPE r [<!ENTITY e 'ent'><!ELEMENT r ANY><!ATTLIST r k CDATA 'd'>]><r k='&e;'>x&e;y<s/></r>",
  @"<q:z xmlns:q='w'><q:y/><![CDATA[cd]]><?pi data?></q:z>",
  @"<r/>" };
static NSString *names[] = { @"a", @"p:b", @"q:y", @"xmlns:p", @"xmlns", @"", @"k", @"r" };

/* Whether inserting b in a would make a cycle (not supported). */
static BOOL
cycle(id a, id b)
{
  for (; a != nil; a = [a parent]) if (a == b) return YES;
  return NO;
}

static void
fuzz_one(NSData *data)
{
  Ops	o = { [data bytes], [data length] };
  id	v[SLOTS] = { nil };
  int	steps = 0, i;

  while (o.n > 0 && steps++ < 60)
    {
      unsigned	op = op8(&o) % 24;
      unsigned	x = op8(&o) % SLOTS, y = op8(&o) % SLOTS, k = op8(&o);
      NSString	*nm = names[k % 8];
      id	a = v[x], b = v[y], r = nil;
      BOOL	set = NO;
      NSAutoreleasePool	*pool = [NSAutoreleasePool new];

      if (getenv("FUZZ_TRACE"))
	fprintf(stderr, "op %u a=v%u(%s kind %u) b=v%u(%s kind %u) k=%u name '%s'\n", op, x,
	  a ? object_getClassName(a) : "nil", (unsigned)KIND(a), y,
	  b ? object_getClassName(b) : "nil", (unsigned)KIND(b), k, [nm UTF8String]);

      NS_DURING
	switch (op)
	  {
	    case 0: r = [[[NSXMLDocument alloc] initWithXMLString: docs[k % 4] options: 0 error: 0] autorelease]; set = YES; break;
	    case 1: r = [NSXMLNode elementWithName: nm]; set = YES; break;
	    case 2: r = [NSXMLNode attributeWithName: nm stringValue: @"av"]; set = YES; break;
	    case 3: r = (k & 1) ? [NSXMLNode textWithStringValue: @"tx"] : [NSXMLNode commentWithStringValue: @"cm"]; set = YES; break;
	    case 4: r = [NSXMLNode namespaceWithName: (k & 1) ? @"p" : @"" stringValue: @"v2"]; set = YES; break;
	    case 5: if ([a childCount] > 0) { r = [a childAtIndex: k % [a childCount]]; set = YES; } break;
	    case 6: r = (k & 1) ? [a parent] : (k & 2) ? [a nextNode] : [a rootDocument]; set = YES; break;
	    case 7: if ([a isKindOfClass: [NSXMLElement class]] && [[a attributes] count]) { r = [[a attributes] objectAtIndex: k % [[a attributes] count]]; set = YES; } break;
	    case 8: if (KIND(a) != NSXMLDTDKind && KIND(a) != NSXMLElementDeclarationKind && KIND(a) != NSXMLEntityDeclarationKind && KIND(a) != NSXMLAttributeDeclarationKind && KIND(a) != NSXMLNamespaceKind) { r = [[a copy] autorelease]; set = YES; } break;
	    case 9: if (KIND(a) != NSXMLDocumentKind) [a detach]; break;
	    case 10: if (!cycle(a, b) && KIND(b) != NSXMLDocumentKind && KIND(a) != NSXMLNamespaceKind) { [b detach]; [a insertChild: b atIndex: k % ([a childCount] + 1)]; } break;
	    case 11: if (!cycle(a, b)) [a addChild: b]; break;
	    case 12: if ([a childCount] > 0) [a removeChildAtIndex: k % [a childCount]]; break;
	    case 13: if (KIND(b) == NSXMLAttributeKind && [a isKindOfClass: [NSXMLElement class]]) { [b detach]; [a addAttribute: b]; } break;
	    case 14: if (KIND(b) == NSXMLNamespaceKind && [a isKindOfClass: [NSXMLElement class]]) [a addNamespace: b]; break;
	    case 15: if ([a isKindOfClass: [NSXMLElement class]]) { if (k & 1) [a removeAttributeForName: nm]; else [a removeNamespaceForPrefix: (k & 2) ? @"p" : @""]; } break;
	    case 16: [a setStringValue: (k & 1) ? @"s" : @""]; break;
	    case 17: if (KIND(a) != NSXMLNamespaceKind || [nm length]) [a setName: nm]; break;
	    case 18: if ([a isKindOfClass: [NSXMLDocument class]]) { if ([b isKindOfClass: [NSXMLDTD class]]) [a setDTD: b]; else if (k & 1) { r = [a DTD]; set = YES; } else if (b == nil) [a setDTD: nil]; } break;
	    case 19: if ([a isKindOfClass: [NSXMLDocument class]] && [b isKindOfClass: [NSXMLElement class]])
	      {
		[b detach]; [a setRootElement: b];
	      } break;
	    case 20: [[a XMLString] length]; [[a description] length]; [a stringValue]; [a name]; [a URI]; [a prefix]; [a localName]; break;
	    case 21: r = [[a nodesForXPath: (k & 1) ? @"//node()" : @"//@*" error: 0] lastObject]; set = YES; break;
	    case 22:
		[a isEqual: b];
	      [a level]; [a index]; [a nextSibling]; [a previousNode]; [a children]; break;
	    case 23: set = YES; break;	/* release it */
	  }
      NS_HANDLER
	set = NO;
      NS_ENDHANDLER
      if (set) { [r retain]; [v[y] release]; v[y] = r; }
      [pool drain];
    }
  for (i = 0; i < SLOTS; i++) [v[i] release];
}
