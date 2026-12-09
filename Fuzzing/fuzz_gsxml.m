/* GNUstep's own libxml2 wrappers (GSXML.h): GSXMLParser building a
 * tree or calling a GSSAXHandler, GSHTMLParser, walking the resulting
 * GSXMLDocument, GSXPathContext queries, and GSXMLRPC decoding XML-RPC
 * method calls and responses (data from the network).
 *
 * The first byte chooses what is done; the rest is the document.
 * Validity checking and entity resolution stay off (the default), so
 * that no file or URL named in the input is read.
 *
 * Known bugs, which nearly every input would reach, are avoided unless
 * the harness is built with -DFUZZ_KNOWN_BUGS (ADDITIONAL_OBJCFLAGS):
 * - GSXMLNode -attributes, -propertiesAsDictionary..., -namespace and
 *   -namespaceDefinitions read the attribute list and namespace fields
 *   of any node as if it were an element (an entity declaration,
 *   reached as the child of an entity reference, gives wild pointers);
 *   they are only called on elements;
 * - GSXPathNodeSet -nodeAtIndex: wraps the namespace nodes that a
 *   namespace:: query returns as GSXMLNode, which then reads them as
 *   nodes; no such query is made.
 */
#include "fuzz_common.h"
#import <GNUstepBase/GSXML.h>

static NSArray	*queries = nil;

static void
walk(GSXMLNode *n, unsigned depth)
{
  for (; n != nil; n = [n next])
    {
      GSXMLNamespace	*ns;

      [n name];
      [n content];
      [n type];
      [n typeDescription];
#ifndef	FUZZ_KNOWN_BUGS
      if ([n type] == 1)	/* XML_ELEMENT_NODE */
#endif
	{
	  [[n attributes] count];
	  [n propertiesAsDictionaryWithKeyTransformationSel: NULL];
	  ns = [n namespace];
	  [ns href];
	  [ns prefix];
	  for (ns = [n namespaceDefinitions]; ns != nil; ns = [ns next])
	    {
	      [ns href];
	      [ns prefix];
	    }
	}
      [n firstChildElement];
      [n nextElement];
      if (depth < 64)
	walk([n firstChild], depth + 1);
    }
}

static void
use(GSXMLDocument *doc)
{
  GSXPathContext	*ctx;
  NSUInteger		i;

  if (doc == nil)
    return;
  [doc encoding];
  [doc version];
  walk([doc root], 0);
  [doc description];
  ctx = [[[GSXPathContext alloc] initWithDocument: doc] autorelease];
  for (i = 0; i < [queries count]; i++)
    {
      GSXPathObject	*r;

      r = [ctx evaluateExpression: [queries objectAtIndex: i]];
      if ([r isKindOfClass: [GSXPathNodeSet class]])
	{
	  GSXPathNodeSet	*s = (GSXPathNodeSet*)r;
	  NSUInteger		c = [s count];
	  NSUInteger		j;

	  for (j = 0; j < c && j < 32; j++)
	    {
	      GSXMLNode	*n = [s nodeAtIndex: j];

	      [n name];
	      [n content];
	    }
	}
      [r description];
    }
}

static void
fuzz_one(NSData *data)
{
  const unsigned char	*b = [data bytes];
  NSUInteger		len = [data length];
  unsigned char		mode;
  NSData		*doc;
  GSXMLParser		*p;

  if (queries == nil)
    queries = [[NSArray alloc] initWithObjects: @"//*", @"//@*",
      @"//text()", @"count(//*)", @"string(/*)",
      @"boolean(//comment())",
#ifdef	FUZZ_KNOWN_BUGS
      @"//*[1]/namespace::*",
#endif
      nil];
  if (len < 1)
    return;
  mode = b[0];
  doc = [data subdataWithRange: NSMakeRange(1, len - 1)];

  switch (mode & 3)
    {
      case 0:	/* XML tree. */
      case 1:	/* XML with the default SAX handler (no tree). */
	if ((mode & 3) == 0)
	  p = [GSXMLParser parserWithData: doc];
	else
	  p = [GSXMLParser parserWithSAXHandler: [GSSAXHandler handler]
				       withData: doc];
	[p substituteEntities: (mode & 4) ? YES : NO];
	[p keepBlanks: (mode & 8) ? YES : NO];
	[p getWarnings: (mode & 0x10) ? YES : NO];
	[p saveMessages: YES];
	if ([p parse])
	  use([p document]);
	[p messages];
	[p lineNumber];
	[p publicID];
	[p systemID];
	break;

      case 2:	/* HTML. */
	p = [GSHTMLParser parserWithData: doc];
	[p keepBlanks: (mode & 8) ? YES : NO];
	[p saveMessages: YES];
	if ([p parse])
	  use([p document]);
	[p messages];
	break;

      case 3:	/* XML-RPC, as received by a server or a client. */
	{
	  GSXMLRPC		*rpc;
	  NSMutableArray	*params = [NSMutableArray array];

	  rpc = [[[GSXMLRPC alloc] initWithURL: @"http://localhost/RPC2"]
	    autorelease];
	  [rpc setCompact: (mode & 4) ? YES : NO];
	  if (mode & 8)
	    {
	      NSString	*m = [rpc parseMethod: doc params: params];

	      [m length];
	      [params description];
	      /* A server answers with the parameters it got. */
	      [rpc buildResponseWithParams: params];
	    }
	  else
	    {
	      NSDictionary	*fault = [rpc parseResponse: doc params: params];

	      [fault description];
	      [params description];
	      [rpc buildMethodCall: @"echo" params: params];
	    }
	}
	break;
    }
}
