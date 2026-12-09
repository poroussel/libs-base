/* The libxml2 based XML classes of the Foundation API: NSXMLParser as
 * created by +alloc when the library is built with libxml2 (it is then
 * GSStrictXMLParser, not the GSSloppyXMLParser of fuzz_xml), and
 * NSXMLDocument/NSXMLNode: parsing, walking the tree, writing it out
 * again, XPath queries.  libxml2 is fuzzed on its own; this exercises
 * GNUstep's code around it.
 *
 * The first byte chooses the options.  If bit 0x10 is set, the input
 * is "<XPath expression>\0<document>", and the expression is evaluated
 * on every node; otherwise the input after the first byte is the
 * document and only fixed queries are made.
 *
 * External entities are never loaded (the parsers' default, which the
 * harness keeps).
 *
 * Known bugs, which nearly every input would reach, are avoided unless
 * the harness is built with -DFUZZ_KNOWN_BUGS (ADDITIONAL_OBJCFLAGS):
 * - an XPath query returning namespace nodes (namespace:: axis) makes
 *   NSXMLNode free them twice; such queries are not made;
 * - an element containing an entity reference (&name; of an entity
 *   that is not predefined) corrupts the heap when its children are
 *   asked for and the document is released; NSXMLDocument is not used
 *   for documents which contain one (this only checks for "&name" in
 *   the bytes, so it misses UTF-16 documents);
 * - a document whose internal DTD subset declares an entity or an
 *   attribute list leads to a bad free() when its NSXMLDTD object is
 *   freed after the document (as happens when both are autoreleased);
 *   NSXMLDocument is not used for documents with an internal subset
 *   ("<!DOCTYPE" followed by "[", same limitation).
 */
#include "fuzz_common.h"

@interface FuzzXMLDocDelegate : NSObject
@end
@implementation FuzzXMLDocDelegate
- (void) parser: (NSXMLParser*)p didStartElement: (NSString*)e
  namespaceURI: (NSString*)n qualifiedName: (NSString*)q
    attributes: (NSDictionary*)a
{ [e length]; [n length]; [q length]; [a description]; }
- (void) parser: (NSXMLParser*)p didEndElement: (NSString*)e
  namespaceURI: (NSString*)n qualifiedName: (NSString*)q
{ [e length]; [n length]; [q length]; }
- (void) parser: (NSXMLParser*)p foundCharacters: (NSString*)s
{ [s length]; }
- (void) parser: (NSXMLParser*)p foundIgnorableWhitespace: (NSString*)s
{ [s length]; }
- (void) parser: (NSXMLParser*)p foundCDATA: (NSData*)d
{ [d length]; }
- (void) parser: (NSXMLParser*)p foundComment: (NSString*)s
{ [s length]; }
- (void) parser: (NSXMLParser*)p foundProcessingInstructionWithTarget: (NSString*)t
	   data: (NSString*)d
{ [t length]; [d length]; }
- (void) parser: (NSXMLParser*)p didStartMappingPrefix: (NSString*)x
	  toURI: (NSString*)u
{ [x length]; [u length]; }
- (void) parser: (NSXMLParser*)p didEndMappingPrefix: (NSString*)x
{ [x length]; }
- (void) parser: (NSXMLParser*)p foundElementDeclarationWithName: (NSString*)n
	  model: (NSString*)m
{ [n length]; [m length]; }
- (void) parser: (NSXMLParser*)p foundAttributeDeclarationWithName: (NSString*)a
     forElement: (NSString*)e type: (NSString*)t defaultValue: (NSString*)d
{ [a length]; [e length]; [t length]; [d length]; }
- (void) parser: (NSXMLParser*)p foundInternalEntityDeclarationWithName: (NSString*)n
	  value: (NSString*)v
{ [n length]; [v length]; }
- (void) parser: (NSXMLParser*)p foundExternalEntityDeclarationWithName: (NSString*)n
       publicID: (NSString*)pub systemID: (NSString*)sys
{ [n length]; [pub length]; [sys length]; }
- (void) parser: (NSXMLParser*)p foundNotationDeclarationWithName: (NSString*)n
       publicID: (NSString*)pub systemID: (NSString*)sys
{ [n length]; [pub length]; [sys length]; }
- (void) parser: (NSXMLParser*)p foundUnparsedEntityDeclarationWithName: (NSString*)n
       publicID: (NSString*)pub systemID: (NSString*)sys
   notationName: (NSString*)not
{ [n length]; [pub length]; [sys length]; [not length]; }
- (void) parser: (NSXMLParser*)p parseErrorOccurred: (NSError*)e
{ [e description]; }
@end

static NSArray	*queries = nil;

#ifndef	FUZZ_KNOWN_BUGS
/* Whether an XPath expression may select namespace nodes. */
static BOOL
namespaceAxis(NSString *xpath)
{
  return (xpath != nil && [xpath rangeOfString: @"namespace"].length > 0)
    ? YES : NO;
}

/* Whether the document may contain a reference to an entity that is not
 * predefined (&lt; &gt; &amp; &quot; &apos; are replaced by the parser).
 */
static BOOL
entityReference(NSData *doc)
{
  const char	*b = [doc bytes];
  NSUInteger	len = [doc length];
  NSUInteger	i;

  for (i = 0; i + 1 < len; i++)
    {
      unsigned char	c;

      if (b[i] != '&')
	continue;
      c = b[i + 1];
      if (c == '#')
	continue;
      if (!(c == '_' || c == ':' || c >= 0x80
	|| (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')))
	continue;
      if ((len - i > 3 && (strncmp(b + i, "&lt;", 4) == 0
	|| strncmp(b + i, "&gt;", 4) == 0))
	|| (len - i > 4 && strncmp(b + i, "&amp;", 5) == 0)
	|| (len - i > 5 && (strncmp(b + i, "&quot;", 6) == 0
	|| strncmp(b + i, "&apos;", 6) == 0)))
	continue;
      return YES;
    }
  return NO;
}

/* Whether the document may have an internal DTD subset. */
static BOOL
internalSubset(NSData *doc)
{
  const char	*b = [doc bytes];
  NSUInteger	len = [doc length];
  NSUInteger	i;

  for (i = 0; i + 9 <= len; i++)
    {
      if (memcmp(b + i, "<!DOCTYPE", 9) == 0)
	return memchr(b + i, '[', len - i) != NULL ? YES : NO;
    }
  return NO;
}
#endif

static void
walk(NSXMLNode *n, NSString *xpath, unsigned depth)
{
  NSArray	*c;
  NSUInteger	i;

  [n name];
  [n localName];
  [n prefix];
  [n URI];
  [n stringValue];
  [n XPath];
  [n index];
  [n level];
  if (xpath != nil)
    [[n nodesForXPath: xpath error: NULL] count];
  if ([n kind] == NSXMLElementKind)
    {
      NSXMLElement	*e = (NSXMLElement*)n;
      NSArray		*a = [e attributes];

      for (i = 0; i < [a count]; i++)
	{
	  NSXMLNode	*at = [a objectAtIndex: i];

	  [at name];
	  [at stringValue];
	  [at URI];
	}
      a = [e namespaces];
      for (i = 0; i < [a count]; i++)
	[[a objectAtIndex: i] stringValue];
      if ([e name] != nil)
	{
	  [e resolveNamespaceForName: [e name]];
	  [[e elementsForName: [e name]] count];
	}
    }
  if (depth > 64)
    return;
  c = [n children];
  for (i = 0; i < [c count]; i++)
    walk([c objectAtIndex: i], xpath, depth + 1);
}

static void
fuzz_one(NSData *data)
{
  static FuzzXMLDocDelegate	*del = nil;
  const unsigned char		*b = [data bytes];
  NSUInteger			len = [data length];
  NSString			*xpath = nil;
  unsigned char			mode;
  NSData			*doc;
  NSXMLParser			*p;
  NSXMLDocument			*d;
  NSUInteger			options;
  NSUInteger			i;

  if (del == nil)
    {
      del = [FuzzXMLDocDelegate new];
      queries = [[NSArray alloc] initWithObjects: @"//*", @"//@*",
	@"//text()", @"//comment()", @"//processing-instruction()",
	@"/*/*[1]", @"..", @"./*/@*",
#ifdef	FUZZ_KNOWN_BUGS
	@"//namespace::*",
#endif
	nil];
    }
  if (len < 1)
    return;
  mode = b[0];
  doc = [data subdataWithRange: NSMakeRange(1, len - 1)];
  if (mode & 0x10)
    {
      const unsigned char	*z = memchr(b + 1, 0, len - 1);

      if (z == NULL)
	return;
      xpath = [[[NSString alloc] initWithBytes: b + 1 length: z - b - 1
	encoding: NSUTF8StringEncoding] autorelease];
      doc = [data subdataWithRange: NSMakeRange(z - b + 1, len - (z - b + 1))];
#ifndef	FUZZ_KNOWN_BUGS
      if (namespaceAxis(xpath))
	xpath = nil;
#endif
    }

  /* The event based parser (GSStrictXMLParser with libxml2). */
  p = [[NSXMLParser alloc] initWithData: doc];
  [p setDelegate: del];
  [p setShouldProcessNamespaces: (mode & 1) ? YES : NO];
  [p setShouldReportNamespacePrefixes: (mode & 2) ? YES : NO];
  [p parse];
  [[p parserError] description];
  [p lineNumber];
  [p columnNumber];
  [p release];

  /* The tree. */
#ifndef	FUZZ_KNOWN_BUGS
  if (entityReference(doc) || internalSubset(doc))
    return;
#endif
  options = NSXMLNodeOptionsNone;
  if (mode & 4)
    options |= NSXMLNodePreserveWhitespace;
  if (mode & 8)
    options |= NSXMLNodePreserveAll & ~(NSXMLNodeLoadExternalEntitiesAlways
      | NSXMLNodeLoadExternalEntitiesSameOriginOnly
      | NSXMLNodeLoadExternalEntitiesNever | NSXMLDocumentValidate);
  d = [[[NSXMLDocument alloc] initWithData: doc options: options error: NULL]
    autorelease];
  if (d == nil)
    return;
  [d characterEncoding];
  [d version];
  [d isStandalone];
  [d documentContentKind];
  [[d DTD] XMLString];
  walk(d, xpath, 0);
  for (i = 0; i < [queries count]; i++)
    {
      NSArray	*r = [d nodesForXPath: [queries objectAtIndex: i] error: NULL];

      if ([r count] > 0)
	[[[r lastObject] XPath] length];
    }
  [[d rootElement] XMLString];
  [d XMLStringWithOptions: (mode & 0x20) ? NSXMLNodePrettyPrint : 0];
  [d canonicalXMLStringPreservingComments: (mode & 0x40) ? YES : NO];

  /* What was written out must be readable again. */
  {
    NSData	*x = [d XMLData];

    if (x != nil)
      [[[NSXMLDocument alloc] initWithData: x options: options error: NULL]
	release];
  }

  /* Copies and edits of the tree. */
  {
    NSXMLDocument	*c = [[d copy] autorelease];
    NSXMLElement	*r = [c rootElement];

    if (r != nil)
      {
	NSXMLElement	*e = [[r copy] autorelease];

	[e detach];
	if ([r childCount] > 0)
	  [r removeChildAtIndex: 0];
	[r addChild: e];
	[c XMLString];
      }
  }
}
