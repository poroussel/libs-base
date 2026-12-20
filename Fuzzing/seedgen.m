/* Generate seed corpora for the fuzz harnesses.
 * Usage: seedgen <outdir>   (creates <outdir>/<harness>/ subdirectories)
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSXML.h>

static NSString	*outDir;

static void
put(NSString *harness, NSString *name, NSData *d)
{
  NSString	*dir = [outDir stringByAppendingPathComponent: harness];

  if (d == nil) return;
  [[NSFileManager defaultManager] createDirectoryAtPath: dir
			    withIntermediateDirectories: YES
					     attributes: nil
						  error: NULL];
  [d writeToFile: [dir stringByAppendingPathComponent: name] atomically: NO];
}

static NSData *
utf8(NSString *s)
{
  return [s dataUsingEncoding: NSUTF8StringEncoding];
}

/* The data a Distributed Objects port sends on a connection: items made
 * of a header (type and length, big endian) and the item's bytes.
 */
static void
item(NSMutableData *m, uint32_t type, const void *bytes, uint32_t length)
{
  uint32_t	h[2];

  h[0] = NSSwapHostIntToBig(type);
  h[1] = NSSwapHostIntToBig(length);
  [m appendBytes: h length: sizeof(h)];
  [m appendBytes: bytes length: length];
}

/* A message: a header item with the message id, the number of items
 * and the first data, then the other items.
 */
static void
message(NSMutableData *m, uint32_t mId, uint32_t nItems, NSData *first)
{
  NSMutableData	*h = [NSMutableData data];
  uint32_t	v[2];

  v[0] = NSSwapHostIntToBig(mId);
  v[1] = NSSwapHostIntToBig(nItems);
  [h appendBytes: v length: sizeof(v)];
  [h appendData: first];
  item(m, 3, [h bytes], [h length]);		/* GSP_HEAD */
}

/* A port item: NSSocketPort sends its TCP port number (big endian) and
 * host address, NSMessagePort a version byte and its socket path.
 */
static void
socketPortItem(NSMutableData *m, uint16_t num, const char *addr)
{
  NSMutableData	*p = [NSMutableData data];
  uint16_t	n = NSSwapHostShortToBig(num);

  [p appendBytes: &n length: 2];
  [p appendBytes: addr length: strlen(addr) + 1];
  item(m, 1, [p bytes], [p length]);		/* GSP_PORT */
}

static void
messagePortItem(NSMutableData *m, const char *path)
{
  NSMutableData	*p = [NSMutableData data];
  unsigned char	version = 0;

  [p appendBytes: &version length: 1];
  [p appendBytes: path length: strlen(path) + 1];
  item(m, 1, [p bytes], [p length]);		/* GSP_PORT */
}

/* The same contents, for both kinds of port. */
static void
putPortSeeds(NSString *name, NSData *coded)
{
  int	kind;

  for (kind = 0; kind < 2; kind++)
    {
      NSMutableData	*m = [NSMutableData data];
      NSString		*h = (kind == 0 ? @"fuzz_socketport"
	: @"fuzz_messageport");

      if (kind == 0)
	socketPortItem(m, 4321, "127.0.0.1");
      else
	messagePortItem(m, "/tmp/NSMessagePort/ports/fuzz.1");
      if (coded == nil)
	{
	  NSData	*d = [NSData dataWithBytes: "data" length: 4];

	  /* A message of five items: header with data, empty data,
	   * data, a port, and data again; then a second message.
	   */
	  message(m, 7, 5, d);
	  item(m, 2, "", 0);			/* GSP_DATA */
	  item(m, 2, "abcdef", 6);
	  if (kind == 0)
	    socketPortItem(m, 1234, "");
	  else
	    messagePortItem(m, "/tmp/NSMessagePort/ports/fuzz.2");
	  item(m, 2, "z", 1);
	  message(m, 8, 1, d);
	}
      else
	message(m, 1, 1, coded);
      put(h, name, m);
    }
}

/* The name server: see the harness for the first byte and operations. */
static void
putGdomapSeeds(void)
{
  /* Two connections from this host, a name registered by the first and
   * looked up by the second, then both connections written to. */
  static const unsigned char	tcp[] = { 0,
    0, 0, 1, 0, 0, 1, 7, 1, 0, 0x14, 9, 1, 0x14, 7, 7, 7 };
  /* A probe from another server, its reply sent, then time passing. */
  static const unsigned char	udp[] = { 0,
    4, 0x24, 0, 1, 1, 2, 9, 1, 7, 7, 0x4e, 0xfe };
  /* A file of interfaces, and one of hosts to probe. */
  static const char		conf[] = "\x02"
    "10.0.0.1 255.255.255.0 10.0.0.255\n# comment\n\0"
    "10.0.0.2\n192.168.1.9\n\0\xff\0\0\0\0\7";
  /* A list of names, and one of servers, received by a client. */
  static const unsigned char	names[] = { 1, 6, 255,
    0, 0, 0, 7, 5, 0x11, 'a', 'l', 'p', 'h', 'a' };
  static const unsigned char	servers[] = { 1, 1, 255,
    0, 0, 0, 2, 10, 0, 0, 1, 10, 0, 0, 2 };

  put(@"fuzz_gdomap", @"tcp", [NSData dataWithBytes: tcp length: sizeof(tcp)]);
  put(@"fuzz_gdomap", @"udp", [NSData dataWithBytes: udp length: sizeof(udp)]);
  put(@"fuzz_gdomap", @"conf",
    [NSData dataWithBytes: conf length: sizeof(conf) - 1]);
  put(@"fuzz_gdomap", @"names",
    [NSData dataWithBytes: names length: sizeof(names)]);
  put(@"fuzz_gdomap", @"servers",
    [NSData dataWithBytes: servers length: sizeof(servers)]);
}

/* The notification server: see the harness for the operations. */
static void
putGdncSeeds(void)
{
  /* Two clients register, one observes a name and the other an object; one
   * is suspended while notifications are posted, then resumed; one is
   * unregistered. */
  static const unsigned char	seq[] = { 0,
    0x00, 0x18, 0x01, 2, 1, 4, 0x19, 1, 4, 2,
    0x03, 0, 1, 2, 0x06, 1, 0x1b, 0, 1, 2, 0x1b, 0, 1, 4, 0x06, 0,
    0x05, 0x80, 1, 4, 0x1f, 1 };
  NSMutableData		*d = [NSMutableData dataWithBytes: seq
						   length: sizeof(seq)];
  int			mode;

  for (mode = 0; mode < 4; mode++)
    {
      ((unsigned char*)[d mutableBytes])[0] = mode;
      put(@"fuzz_gdnc", [NSString stringWithFormat: @"mode%d", mode], d);
    }
}

/* The network streams: see the harness for the modes and operations. */
static void
putStreamSeeds(void)
{
  static const unsigned char	modes[] = { 0x00, 0x01, 0x02, 0x03, 0x04, 0x05,
    0x06, 0x07, 0x08, 0x09, 0x0d, 0x11, 0x31, 0x51, 0x80, 0x81 };
  /* Options, data from the peer, read and write, then the peer closes. */
  static const unsigned char	seq[] = { 0, 0, 0x02, 0x20, 0, 0x0b, 0x01, 0x20,
    0x04, 0x03, 0x40, 0, 0x0b, 0x02, 0, 0x88 };
  NSMutableData		*d = [NSMutableData dataWithBytes: seq
						   length: sizeof(seq)];
  unsigned		i;

  for (i = 0; i < sizeof(modes); i++)
    {
      ((unsigned char*)[d mutableBytes])[0] = modes[i];
      put(@"fuzz_stream", [NSString stringWithFormat: @"mode%02x", modes[i]],
	d);
    }
}

int
main(int argc, char **argv)
{
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];
  NSArray		*objs;
  NSUInteger		i;

  outDir = [NSString stringWithUTF8String: argc > 1 ? argv[1] : "corpus"];
  putGdomapSeeds();
  putGdncSeeds();
  putStreamSeeds();
  objs = [NSArray arrayWithObjects:
    @"hello",
    [NSString stringWithFormat: @"%C%C caf%C", 0x20ac, 0xd83d, 0xe9],
    [NSNumber numberWithInt: 42],
    [NSNumber numberWithLongLong: -1234567890123LL],
    [NSNumber numberWithUnsignedLongLong: 18446744073709551615ULL],
    [NSNumber numberWithDouble: 3.25],
    [NSNumber numberWithBool: YES],
    [NSDate dateWithTimeIntervalSinceReferenceDate: 1000.5],
    [NSData dataWithBytes: "\x00\x01\x02\xff" length: 4],
    [NSArray arrayWithObjects: @"a", @"b", [NSArray array], nil],
    [NSDictionary dictionaryWithObjectsAndKeys:
      @"v", @"k",
      [NSNumber numberWithInt: 1], @"n",
      [NSArray arrayWithObjects: @"x", [NSDictionary dictionary], nil], @"arr",
      [NSData dataWithBytes: "abc" length: 3], @"data",
      [NSDate date], @"date",
      nil],
    nil];

  for (i = 0; i < [objs count]; i++)
    {
      id	o = [objs objectAtIndex: i];
      NSString	*n = [NSString stringWithFormat: @"%lu", (unsigned long)i];
      NSData	*b;

      b = [NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListBinaryFormat_v1_0 options: 0 error: NULL];
      put(@"fuzz_plist", [n stringByAppendingString: @".bin"], b);
      if ([b length] > 8)
	put(@"fuzz_bplist", n, [b subdataWithRange:
	  NSMakeRange(8, [b length] - 8)]);
      put(@"fuzz_plist", [n stringByAppendingString: @".xml"],
	[NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListXMLFormat_v1_0 options: 0 error: NULL]);
      put(@"fuzz_plist", [n stringByAppendingString: @".gs"],
	[NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListGNUstepFormat options: 0 error: NULL]);
      put(@"fuzz_plist", [n stringByAppendingString: @".ostep"],
	[NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListOpenStepFormat options: 0 error: NULL]);
      put(@"fuzz_plist", [n stringByAppendingString: @".gsbin"],
	[NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListGNUstepBinaryFormat options: 0 error: NULL]);
      put(@"fuzz_xml", n,
	[NSPropertyListSerialization dataWithPropertyList: o
	format: NSPropertyListXMLFormat_v1_0 options: 0 error: NULL]);
      put(@"fuzz_keyed", n, [NSKeyedArchiver archivedDataWithRootObject: o]);
      put(@"fuzz_unarchiver", n, [NSArchiver archivedDataWithRootObject: o]);
      if ([NSJSONSerialization isValidJSONObject: o])
	put(@"fuzz_json", n, [NSJSONSerialization dataWithJSONObject: o
	  options: NSJSONWritingPrettyPrinted error: NULL]);
    }
  /* Archives of a few non-plist classes. */
  put(@"fuzz_keyed", @"set", [NSKeyedArchiver archivedDataWithRootObject:
    [NSSet setWithObjects: @"a", [NSNumber numberWithFloat: 1.5],
    [NSURL URLWithString: @"http://x/y"], [NSNull null], nil]]);
  put(@"fuzz_unarchiver", @"set", [NSArchiver archivedDataWithRootObject:
    [NSSet setWithObjects: @"a", [NSValue valueWithRange: NSMakeRange(1,2)],
    [NSURL URLWithString: @"http://x/y"], [NSNull null], nil]]);

  put(@"fuzz_json", @"s1", utf8(@"[\"\\u00e9\\ud83d\\ude00\\n\", 1e308, -0.5, true, null, {\"a\":[]}]"));
  put(@"fuzz_json", @"s2", utf8(@"\"\\uD800\""));
  put(@"fuzz_json", @"s3", utf8(@"12345678901234567890123"));

  put(@"fuzz_xml", @"ns", utf8(@"<?xml version=\"1.0\"?>\n<!DOCTYPE x [<!ENTITY e \"v\">]>"
    @"<a:r xmlns:a=\"urn:a\" b='1' c=\"&amp;&#x41;&#66;&e;\"><![CDATA[x]]>"
    @"<!-- c --><?pi data?><a:c/>t&lt;</a:r>"));

  put(@"fuzz_mime", @"simple", utf8(@"From: a@b\r\nSubject: =?utf-8?q?h=C3=A9?=\r\n"
    @"Content-Type: text/plain; charset=iso-8859-1\r\n"
    @"Content-Transfer-Encoding: quoted-printable\r\n\r\ncaf=E9 =\r\nx\r\n"));
  put(@"fuzz_mime", @"multipart", utf8(@"MIME-Version: 1.0\r\n"
    @"Content-Type: multipart/mixed; boundary=\"XX\"\r\n\r\npre\r\n--XX\r\n"
    @"Content-Type: text/plain\r\n\r\npart1\r\n--XX\r\n"
    @"Content-Type: application/octet-stream\r\n"
    @"Content-Transfer-Encoding: base64\r\n\r\naGVsbG8gd29ybGQ=\r\n"
    @"--XX\r\nContent-Type: message/rfc822\r\n\r\nSubject: in\r\n\r\nbody\r\n--XX--\r\n"));
  put(@"fuzz_mime", @"http", utf8(@"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n"
    @"Content-Type: text/html; charset=utf-8\r\n\r\n5\r\nhello\r\n0\r\n\r\n"));
  put(@"fuzz_mime", @"http2", utf8(@"HTTP/1.0 100 Continue\r\n\r\nHTTP/1.0 200 OK\r\n"
    @"Content-Length: 3\r\nSet-Cookie: a=b; path=/\r\n\r\nabc"));

  /* NSPortCoder messages: encode each object with a coder whose
   * components array is empty, then take the encoded data. */
  for (i = 0; i < [objs count]; i++)
    {
      NSPort		*port = [NSPort port];
      NSPortCoder	*c;

      c = [[NSPortCoder alloc] initWithReceivePort: port sendPort: port
	components: nil];
      [c encodeObject: [objs objectAtIndex: i]];
      [c encodeObject: [NSValue valueWithRange: NSMakeRange(3, 4)]];
      {
	/* Strip the space reserved for the port's own header. */
	NSData		*d = [[c performSelector: @selector(_components)]
	  objectAtIndex: 0];
	NSUInteger	r = [port reservedSpaceLength];

	put(@"fuzz_portcoder", [NSString stringWithFormat: @"%lu",
	  (unsigned long)i], [d subdataWithRange:
	  NSMakeRange(r, [d length] - r)]);
	putPortSeeds([NSString stringWithFormat: @"%lu", (unsigned long)i],
	  [d subdataWithRange: NSMakeRange(r, [d length] - r)]);
      }
      [c release];
    }

  putPortSeeds(@"items", nil);

  /* NSSerializer: the first byte chooses how NSDeserializer is called
   * (see fuzz_serializer.m).  NSSerializer only takes strings, data,
   * arrays and dictionaries.
   */
  {
    NSArray	*pl = [NSArray arrayWithObjects:
      @"hello",
      [NSString stringWithFormat: @"%C%C caf%C", 0x20ac, 0xd83d, 0xe9],
      [NSData dataWithBytes: "\x00\x01\x02\xff" length: 4],
      [NSArray arrayWithObjects: @"a", @"b", @"a", [NSArray array], nil],
      [NSDictionary dictionaryWithObjectsAndKeys:
	@"v", @"k",
	[NSArray arrayWithObjects: @"x", [NSDictionary dictionary], nil], @"arr",
	[NSData dataWithBytes: "abc" length: 3], @"data",
	@"v", @"k2", nil],
      nil];
    unsigned char	modes[] = { 0, 1, 2, 4, 5, 8 };
    NSUInteger		j;
    NSUInteger		k;

    for (j = 0; j < [pl count]; j++)
      {
	NSData	*s = [NSSerializer serializePropertyList: [pl objectAtIndex: j]];

	for (k = 0; k < sizeof(modes); k++)
	  {
	    NSMutableData	*m = [NSMutableData dataWithBytes: &modes[k]
							   length: 1];

	    [m appendData: s];
	    if (modes[k] & 8)
	      [m appendData: s];
	    put(@"fuzz_serializer", [NSString stringWithFormat: @"%lu.%u",
	      (unsigned long)j, (unsigned)modes[k]], m);
	  }
      }
  }

  /* The libxml2 based parsers: a mode byte, then the document (for
   * fuzz_xmldoc with mode 0x10, an XPath expression and a nul first).
   */
  {
    NSMutableArray	*docs = [NSMutableArray array];
    NSArray		*params;
    GSXMLRPC		*rpc;
    NSUInteger		j;

    [docs addObject: @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      @"<!DOCTYPE r [<!ELEMENT r ANY><!ATTLIST r a CDATA #IMPLIED>"
      @"<!ENTITY e \"ent\"><!NOTATION n SYSTEM \"x\">]>\n"
      @"<r xmlns=\"urn:d\" xmlns:p=\"urn:p\" a=\"1\" p:b='2'>"
      @"<p:c>t &e; &#x20AC;</p:c><![CDATA[<x>]]><!-- c --><?pi d?>"
      @"<e/>  <f g=\"&lt;&amp;\">u</f></r>"];
    [docs addObject: [[[NSString alloc] initWithData:
      [NSPropertyListSerialization dataWithPropertyList:
	[objs lastObject] format: NSPropertyListXMLFormat_v1_0
	options: 0 error: NULL] encoding: NSUTF8StringEncoding]
	autorelease]];
    [docs addObject: @"<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?>"
      @"<a><b x='1'/><b x='2'>caf&#233;</b><c:d xmlns:c='urn:c'/></a>"];
    for (j = 0; j < [docs count]; j++)
      {
	NSData			*d = utf8([docs objectAtIndex: j]);
	unsigned char		modes[] = { 0, 3, 0x0c, 0x6f };
	NSUInteger		k;

	for (k = 0; k < sizeof(modes); k++)
	  {
	    NSMutableData	*m;

	    m = [NSMutableData dataWithBytes: &modes[k] length: 1];
	    [m appendData: d];
	    put(@"fuzz_xmldoc", [NSString stringWithFormat: @"%lu.%u",
	      (unsigned long)j, (unsigned)modes[k]], m);
	    m = [NSMutableData dataWithBytes: &modes[k] length: 1];
	    [m appendData: d];
	    put(@"fuzz_gsxml", [NSString stringWithFormat: @"%lu.%u",
	      (unsigned long)j, (unsigned)(modes[k] & 0x1d)], m);
	  }
	{
	  NSMutableData	*m;
	  unsigned char	mode = 0x10;

	  m = [NSMutableData dataWithBytes: &mode length: 1];
	  [m appendData: utf8(@"//*[@a or @x]/text()")];
	  [m appendBytes: "" length: 1];
	  [m appendData: d];
	  put(@"fuzz_xmldoc", [NSString stringWithFormat: @"%lu.xpath",
	    (unsigned long)j], m);
	}
      }
    {
      NSMutableData	*m;
      unsigned char	mode = 2;

      m = [NSMutableData dataWithBytes: &mode length: 1];
      [m appendData: utf8(@"<!DOCTYPE html><html><head><title>t</title>"
	@"<meta charset=utf-8></head><body><p class=x>a<br>b<p>c &amp; d"
	@"<table><tr><td>1<td>2</table><script>if (a<b) x();</script>"
	@"<!-- c --></body></html>")];
      put(@"fuzz_gsxml", @"html", m);
    }
    /* XML-RPC: a call (mode 3|8) and responses (mode 3), from GSXMLRPC
     * itself.
     */
    rpc = [[GSXMLRPC alloc] initWithURL: @"http://localhost/RPC2"];
    params = [NSArray arrayWithObjects: @"s", [NSNumber numberWithInt: 3],
      [NSNumber numberWithDouble: 2.5], [NSNumber numberWithBool: YES],
      [NSDate dateWithTimeIntervalSinceReferenceDate: 0],
      [NSData dataWithBytes: "bin" length: 3],
      [NSArray arrayWithObjects: @"a", [NSNumber numberWithInt: 9], nil],
      [NSDictionary dictionaryWithObjectsAndKeys: @"v", @"k", nil], nil];
    {
      NSMutableData	*m;
      unsigned char	mode = 0x0b;

      m = [NSMutableData dataWithBytes: &mode length: 1];
      [m appendData: utf8([rpc buildMethodCall: @"x.y" params: params])];
      put(@"fuzz_gsxml", @"rpc-call", m);
      mode = 3;
      m = [NSMutableData dataWithBytes: &mode length: 1];
      [m appendData: utf8([rpc buildResponseWithParams: params])];
      put(@"fuzz_gsxml", @"rpc-response", m);
      m = [NSMutableData dataWithBytes: &mode length: 1];
      [m appendData: utf8([rpc buildResponseWithFaultCode: 4
	andString: @"Too many parameters"])];
      put(@"fuzz_gsxml", @"rpc-fault", m);
    }
    [rpc release];
  }

  /* Seeds for the string parsers. */
  {
    NSArray	*a;
    NSUInteger	j;

    a = [NSArray arrayWithObjects:
      @"http://user:pw@www.example.com:8080/a/b/c.html;p=1?q=1&r=%20#frag",
      @"https://[::1]:443/x\n../y/./z?a#b",
      @"file:///tmp/a%20b/c.txt\n//host/share",
      @"mailto:someone@example.com\n?subject=hi",
      @"ftp://ftp.example.com/pub/\n;type=i",
      @"http://a/b/c/d;p?q\n../../../g",
      @"//example.com:/path\n#only",
      @"data:text/plain;base64,SGVsbG8=",
      @"relative/path?x=%E2%82%AC", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_url", [NSString stringWithFormat: @"%lu", (unsigned long)j],
	utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects: @"{var}", @"{+path}/here", @"{#hello}",
      @"X{.list*}", @"{/list,var}", @"{;keys*}", @"{?var,hello,empty}",
      @"{&list}", @"{var:3}{hello:5}", @"http://h/{+path:6}/{?keys*}",
      @"{undef}{n}{null}", @"%7B{var}%7D", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_uritemplate", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"name == 'value' AND n > 2", @"%K == %@", @"name BEGINSWITH[cd] \"va\"",
      @"ANY list IN {'a', 'b'}", @"SUBQUERY(list, $x, $x == 'a').@count > 0",
      @"n BETWEEN {1, 5}", @"name MATCHES 'v.*' OR NOT (n < 1)",
      @"sub.x LIKE[c] %@", @"list[FIRST] == 'a' && list[SIZE] = 3",
      @"FUNCTION(name, 'length') == 5", @"n + 2 * 3 - 1 / 4 ** 2 == $V",
      @"TRUEPREDICATE", @"%@ CONTAINS name", @"list[1] ==[n] 'b'",
      @"0x1F == 31 AND 1e3 > 0.5 AND nil == NULL", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_predicate", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects: @"aGVsbG8gd29ybGQ=", @"YQ==\r\nYg==",
      @"QUJD REVG\n", @"////", @"0123456789abcdefABCDEF", @"<01 02 0a>",
      @"=", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_base64", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    for (j = 0; j < 64; j++)
      {
	char	b[] = "\x00\x00hello \xe9t\xe9 \x1b$B\x30\x22\x1b(B \xc3\xa9 \x80\xff";

	b[0] = j;
	b[1] = j * 7;
	put(@"fuzz_encoding", [NSString stringWithFormat: @"%lu",
	  (unsigned long)j], [NSData dataWithBytes: b length: sizeof(b) - 1]);
      }

    a = [NSArray arrayWithObjects:
      @"http://www.example.com/a/b\nSet-Cookie: id=a3fWa; Expires=Wed, 21 Oct 2015 07:28:00 GMT; Path=/; Domain=.example.com; Secure; HttpOnly",
      @"https://x.org/\nSet-Cookie: a=b, c=d; max-age=100; path=/p",
      @"http://h/\nSet-Cookie2: n=\"v\"; Version=1; Port=\"80,8080\"; Comment=\"c\"; CommentURL=\"http://h/c\"; Discard",
      @"http://h:81/\nSet-Cookie: x=\"quoted;value\"; Expires=Thu, 01-Jan-1970 00:00:01 GMT",
      nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_cookie", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n"
	@"Content-Disposition: attachment; filename=\"r\\\"e.txt\"\r\n"
	@"Transfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n0\r\n\r\n",
      @"HTTP/1.1 302 Found\r\nLocation: ../other?x=1\r\nSet-Cookie: s=1; Path=/\r\n"
	@"Content-Length: 0\r\n\r\n",
      @"HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Digest realm=\"r@h\", "
	@"qop=\"auth,auth-int\", nonce=\"dcd98b7102dd2f0e8b11d0f600bfb0c093\", "
	@"opaque=\"5ccc069c403ebaf9f0171e9517f40e41\", algorithm=MD5\r\n"
	@"Content-Length: 0\r\n\r\n",
      @"HTTP/1.0 401 No\r\nWWW-Authenticate: Basic realm=\"x\"\r\n\r\n",
      @"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 204 No Content\r\n\r\n",
      @"HTTP/1.1 200 OK\r\nContent-Type: multipart/byteranges; boundary=B\r\n\r\n"
	@"--B\r\nContent-Range: bytes 0-1/4\r\n\r\nab\r\n--B--\r\n", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_http", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    /* The same for fuzz_urlprotocol, after its options, and followed by a
     * second connection (0xff 'n').
     */
    for (j = 0; j < [a count] * 6; j++)
      {
	static const char	opts[6][3] = { {0, 0, 0}, {4, 0, 0}, {2, 1, 2},
	  {3, 2, 1}, {8, 3, 3}, {1, 4, 1} };
	NSMutableData		*m;

	m = [NSMutableData dataWithBytes: opts[j % 6] length: 3];
	[m appendData: utf8([a objectAtIndex: j / 6])];
	[m appendBytes: "\xffn" length: 2];
	[m appendData: utf8(@"HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhe")];
	[m appendBytes: "\xff" "c" length: 2];
	[m appendData: utf8(@"llo")];
	put(@"fuzz_urlprotocol", [NSString stringWithFormat: @"%lu",
	  (unsigned long)j], m);
      }

    /* And for fuzz_urlsession: the kind of task and whether the delegate
     * answers about redirects, what it does and when, what the program does.
     */
    for (j = 0; j < [a count] * 8; j++)
      {
	static const char	opts[8][3] = { {0, 0, 0}, {0x20, 0, 0},
	  {1, 0, 1}, {2, 0, 0}, {0x13, 0, 0}, {0, 0x09, 0}, {0, 0x12, 8},
	  {0x21, 0, 4} };
	NSMutableData		*m;

	m = [NSMutableData dataWithBytes: opts[j % 8] length: 3];
	[m appendData: utf8([a objectAtIndex: j / 8])];
	[m appendBytes: "\xffn" length: 2];
	[m appendData: utf8(@"HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhe")];
	[m appendBytes: "\xff" "c" length: 2];
	[m appendData: utf8(@"llo")];
	put(@"fuzz_urlsession", [NSString stringWithFormat: @"%lu",
	  (unsigned long)j], m);
      }

    /* And for fuzz_urlhandle: the request, and what the client does. */
    for (j = 0; j < [a count] * 6; j++)
      {
	static const char	opts[6][2] = { {0, 0}, {0x12, 0}, {4, 0},
	  {0x50, 0}, {0, 0x09}, {0, 0x11} };
	NSMutableData		*m;

	m = [NSMutableData dataWithBytes: opts[j % 6] length: 2];
	[m appendData: utf8([a objectAtIndex: j / 6])];
	[m appendBytes: "\xfe" "c" length: 2];
	[m appendData: utf8(@"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok")];
	put(@"fuzz_urlhandle", [NSString stringWithFormat: @"http%lu",
	  (unsigned long)j], m);
      }

    /* FTP sessions: '|' is the end of a piece, '^' of a connection. */
    a = [NSArray arrayWithObjects:
      @"220 a\r\n|331 b\r\n|230 c\r\n|200 d\r\n|227 P (127,0,0,1,4,5)\r\n"
	@"|150 e\r\n|226 f\r\n^he|llo",
      @"220 a\r\n|331 b\r\n|230 c\r\n|200 d\r\n|227 P (127,0,0,1,4,5)\r\n"
	@"|550 e\r\n|550 a: not a plain file\r\n^||||||",
      @"220-a\r\n b\r\n220 c\r\n|230 d\r\n|200 e\r\n|227 (1,2)\r\n",
      @"~|\1" @"220 a~~b\r\n|33|1 b\r\n|530 no\r\n", nil];
    for (j = 0; j < [a count] * 5; j++)
      {
	static const char	opts[5][2] = { {1, 0}, {3, 0}, {0x41, 0},
	  {1, 0x09}, {1, 0x11} };
	const char		*p = [[a objectAtIndex: j / 5] UTF8String];
	NSMutableData		*m;

	m = [NSMutableData dataWithBytes: opts[j % 5] length: 2];
	for (; *p != '\0'; p++)
	  {
	    if (*p == '|')
	      [m appendBytes: "\xfe" "c" length: 2];
	    else if (*p == '^')
	      [m appendBytes: "\xfe" "n" length: 2];
	    else if (*p == '~')		/* A telnet command. */
	      [m appendBytes: "\xff\xfd" length: 2];
	    else
	      [m appendBytes: p length: 1];
	  }
	put(@"fuzz_urlhandle", [NSString stringWithFormat: @"ftp%lu",
	  (unsigned long)j], m);
      }
  }

  /* NSTimeZone: the zones shipped with the system, if any. */
  {
    NSArray	*zones = [NSArray arrayWithObjects: @"UTC", @"Europe/Paris",
      @"America/New_York", @"Australia/Lord_Howe", @"Asia/Kolkata",
      @"America/Sao_Paulo", @"Pacific/Chatham", @"Africa/Casablanca", nil];
    NSUInteger	j;

    for (j = 0; j < [zones count]; j++)
      {
	NSString	*z = [zones objectAtIndex: j];

	put(@"fuzz_tzif", [z stringByReplacingOccurrencesOfString: @"/"
	  withString: @"_"], [NSData dataWithContentsOfFile:
	  [@"/usr/share/zoneinfo" stringByAppendingPathComponent: z]]);
      }
  }

  /* Seeds for the parsers of program supplied strings. */
  {
    NSArray	*a;
    NSUInteger	j;

    a = [NSArray arrayWithObjects: @"%d %i %u %x %X %o %c %%",
      @"%@ and %s", @"%5.2f|%-10e|%+g|%#a|%E|%G", @"%*d %.*s %-*.*@",
      @"%lld %llu %hhd %hd %ld %zu %td %jd %qd", @"%p %ls %S %C %lc",
      @"%08.3Lf %'d % d", @"plain text, no directives", @"%", @"%-#0+ 12.7@",
      nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_format", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"\x01\x02\x03\x07\n  -123 0x1F 3.5e10 abc",
      @"\x40\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0b\n42 -9223372036854775809 18446744073709551616",
      @"\x20\x07\x06\x0b\x10\n1,5 2.25 -0,0 1e-400 inf nan",
      @"\x60\x08\x09\x0b\x0c\n0x1.8p3 -0X.1P-2 ab xyz",
      @"\x01\x0a\x0a\x0a\n123456789012345678901234567890.123456789e-20",
      nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_scanner", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects: @"123.456\n-0.001", @"1e127\n1e-128",
      @"99999999999999999999999999999999999999\n3",
      @"-.5\n0", @"NaN\n1", @"12345678901234567890.1234567890e-40\n7\nx",
      @"0.000000000000000000000000000001\n-1e10", @"3,14\n2,5\nlocale", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_decimal", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"%Y-%m-%d %H:%M:%S %z\n2024-02-29 13:05:09 +0100",
      @"%a, %d %b %Y %I:%M:%S %p %Z\nThu, 29 Feb 2024 01:05:09 PM GMT",
      @"%A %B %e %y %j %F %w %c\nThursday February 29 24 060 123 4",
      @"%x %X %%\n02/29/24 13:05:09 %",
      @"%Y%m%dT%H%M%S%z\n20240229T130509-0800",
      @"%d/%m/%Y %H.%M\n31/12/1999 23.59", @"%G-W%V-%u\n2024-W09-4", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_calendardate", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"\x01(a)(X)?b\n[$1|$2]\nabc aXbc", @"\x01\\w+\n$0$0\nhello world",
      @"\x08^\\d+$\n#\n12\n34\nx5",
      @"\x02(?<n>\\p{L}+)\\s*\n\\$${n}\nété ok",
      @"\x10" @"a.c\n\\\\$1\nabc a\nc", @"\x01(?i)(\\b\\w)(\\w*)\n$2$1\nThe Quick Fox",
      nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_regex", [NSString stringWithFormat: @"%lu",
	(unsigned long)j], utf8([a objectAtIndex: j]));

    {
      NSArray	*sets = [NSArray arrayWithObjects:
	[NSCharacterSet letterCharacterSet],
	[NSCharacterSet whitespaceCharacterSet],
	[NSCharacterSet characterSetWithCharactersInString:
	  [NSString stringWithFormat: @"az%C%C", 0xd83d, 0xde00]],
	[NSCharacterSet characterSetWithRange: NSMakeRange(0x10000, 300)],
	nil];

      for (j = 0; j < [sets count]; j++)
	put(@"fuzz_charset", [NSString stringWithFormat: @"%lu",
	  (unsigned long)j], [[sets objectAtIndex: j] bitmapRepresentation]);
    }
  }

  /* Harnesses reading operations: pseudo-random bytes, always the same. */
  {
    NSArray	*names = [NSArray arrayWithObjects: @"fuzz_indexset",
      @"fuzz_attrstring", @"fuzz_xmledit", nil];
    NSArray	*a;
    NSMutableData	*ops = [NSMutableData dataWithLength: 60];
    uint32_t	r = 1;
    unsigned	i, j, k;

    for (i = 0; i < [names count]; i++)
      for (j = 0; j < 5; j++)
	{
	  NSMutableData	*d = [NSMutableData dataWithLength: 20 << j];

	  for (k = 0; k < [d length]; k++)
	    {
	      r = r * 1103515245 + 12345;
	      ((uint8_t*)[d mutableBytes])[k] = r >> 16;
	    }
	  put([names objectAtIndex: i], [NSString stringWithFormat: @"%u", j], d);
	}

    /* Mode, characters, nul, then operations. */
    a = [NSArray arrayWithObjects: @"Hello World", @"/usr/lib/../x.y/",
      @"~/a//b.tar.gz", @"12.5e3 ", @"a\nb\r\nc\r", @"%41%zz%C3%A9",
      @"{a=1;b=(x,y);}", @"\"k\"=\"v\";\n/*c*/\"a\";", @" -42 YES", nil];
    for (j = 0; j < [a count]; j++)
      for (i = 0; i < 2; i++)
	{
	  NSMutableData	*d = [NSMutableData data];
	  uint8_t	mode = i;

	  for (k = 0; k < [ops length]; k++)
	    {
	      r = r * 1103515245 + 12345;
	      ((uint8_t*)[ops mutableBytes])[k] = r >> 16;
	    }
	  [d appendBytes: &mode length: 1];
	  [d appendData: [[a objectAtIndex: j] dataUsingEncoding:
	    i ? NSUTF16BigEndianStringEncoding : NSISOLatin1StringEncoding]];
	  [d appendBytes: "\0" length: 1 + i];	// "\0" is two nuls
	  [d appendData: ops];
	  put(@"fuzz_string", [NSString stringWithFormat: @"%u-%u", j, i], d);
	}

    a = [NSArray arrayWithObjects: @"\x10#,##0.00;(#,##0.00)\n1,234.50",
      @"\x03$ 0000.##E0\n-12", @"\x05'q'#%\n50%", @"\x20@@@\n\u00a41.5", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_numfmt", [NSString stringWithFormat: @"%u", j],
	utf8([a objectAtIndex: j]));

    a = [NSArray arrayWithObjects:
      @"\x10yyyy-MM-dd HH:mm:ss ZZZZ\n2024-02-29 13:05:09 +0100",
      @"\x01%Y-%m-%d %H:%M\n2024-02-29 13:05",
      @"\x08" @"EEE, d MMM yyyy 'at' hh:mm a zzz\nThu, 29 Feb 2024 at 01:05 PM GMT",
      @"\x10x\n2024-02-29T13:05:09Z", @"\x03x\nnext tuesday dinner", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_datefmt", [NSString stringWithFormat: @"%u", j],
	utf8([a objectAtIndex: j]));

    /* The first character modulo 8 chooses the parser. */
    a = [NSArray arrayWithObjects: @"0v24@0:8{_NSRange=QQ}16",
      @"0Vv@:^{a=b^{c}}[12i](u=id)b3", @"1{a=\"x\"i\"y\"[3{b=cd}]}",
      @"2{{1, 2}, {3.5, -4}}", @"3E621E1F8-C36C-495A-93FC-0C247A3E6E5F",
      @"4Europe/Paris", @"4GMT+0130", @"5fr_FR@calendar=gregorian",
      @"5zh-Hant-TW", @"6a.@count", @"6a.@max.self", @"6d.b", @"7::1",
      @"7NSString", nil];
    for (j = 0; j < [a count]; j++)
      put(@"fuzz_types", [NSString stringWithFormat: @"%u", j],
	utf8([a objectAtIndex: j]));

    /* Method types, nul, then values. */
    a = [NSArray arrayWithObjects: @"v24@0:8i16", @"@32@0:8{_NSRange=QQ}16",
      @"v@:{a=[4i]}", @"V@:^{x=@\"NSString\"[9c]}d",
      @"{_NSRect={_NSPoint=dd}{_NSSize=dd}}@:(u=id)b", @"i@:{s=b0I3b3I4}",
      nil];
    for (j = 0; j < [a count]; j++)
      {
	NSMutableData	*d = [NSMutableData dataWithData:
	  utf8([a objectAtIndex: j])];

	[d appendBytes: "\0\1\2\3" length: 4];
	put(@"fuzz_invocation", [NSString stringWithFormat: @"%u", j], d);
      }
  }

  [pool drain];
  return 0;
}
