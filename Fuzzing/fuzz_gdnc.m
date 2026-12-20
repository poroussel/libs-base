/* The distributed notification server (Tools/gdnc.m), given sequences of
 * what its clients can ask.  The clients are objects of this program, not
 * proxies (fuzz_portcoder and the port harnesses are for Distributed
 * Objects): they can fail, and while one is sent a notification anything
 * may happen, as when gdnc waits to write to a client.
 *
 * The notifications received are checked against a simple model of the
 * observers: only those registered and matching get one, and all of them
 * do, at once or when the client is no longer suspended.
 *
 * The first byte: bit 0 allows arguments which are not strings, bit 1 lets
 * clients fail or do other things when sent a notification.
 */
#include "fuzz_common.h"
#include <stdlib.h>

#define	NSLog(...)	do {} while (0)
#define	main		gdnc_main
#include "../Tools/gdnc.m"
#undef	main
#undef	NSLog

#define	NCONN	4
#define	NCLIENT	3
#define	NOBS	64

static const uint8_t	*src;
static size_t		left;
static int		mode;
static int		depth;
static BOOL		exact;	/* Is the number received known?	*/
static GDNCServer	*server;

static unsigned
byte(void)
{
  if (left == 0) return 0;
  left--;
  return *src++;
}

static void
die(const char *why)
{
  fprintf(stderr, "fuzz_gdnc: %s\n", why);
  abort();
}

/* What a client asked to observe. */
typedef struct {
  BOOL		used;
  int		client;		/* Index in clients[].	*/
  uint64_t	observer;
  NSString	*name;
  NSString	*object;
  unsigned	behavior;
  unsigned	queued;		/* While suspended.	*/
  unsigned	expected;
  unsigned	received;
} observation;

static observation	model[NOBS];

@interface	FuzzConnection : NSObject
{
@public
  BOOL	valid;
}
@end
@implementation	FuzzConnection
- (void) setDelegate: (id)d
{
}
- (void) setRequestTimeout: (NSTimeInterval)t
{
}
- (void) invalidate
{
  if (valid)
    {
      valid = NO;
      [[NSNotificationCenter defaultCenter]
	postNotificationName: NSConnectionDidDieNotification object: self];
    }
}
@end

/* Stands for a proxy whose connection is lost: anything raises. */
@interface	FuzzDead : NSObject
@end
@implementation	FuzzDead
- (NSUInteger) hash
{
  [NSException raise: NSInvalidReceivePortException format: @"lost"];
  return 0;
}
- (BOOL) isEqual: (id)o
{
  [NSException raise: NSInvalidReceivePortException format: @"lost"];
  return NO;
}
- (id) copyWithZone: (NSZone*)z
{
  return RETAIN(self);
}
@end

@interface	FuzzClient : NSObject
{
@public
  FuzzConnection	*connection;
  int			number;
}
@end

static FuzzConnection	*conns[NCONN];
static FuzzClient	*clients[NCONN * NCLIENT];
static BOOL		suspended[NCONN * NCLIENT];

static void	operation(void);

@implementation	FuzzClient
- (void) dealloc
{
  RELEASE(connection);
  [super dealloc];
}
- (BOOL) isProxy
{
  return YES;
}
- (void) setProtocolForProxy: (Protocol*)p
{
}
- (id) connectionForProxy
{
  return connection;
}
- (oneway void) postNotificationName: (NSString*)name
			      object: (NSString*)object
			    userInfo: (NSData*)info
			    selector: (NSString*)aSelector
				  to: (uint64_t)observer
{
  unsigned	b;
  int		i = (int)observer - 1;

  if (observer < 1 || observer > NOBS || model[i].used == NO)
    {
      die("sent to an observer which was removed");
    }
  if (model[i].client != number)
    {
      die("sent to the wrong client");
    }
  if ((model[i].name && [model[i].name isEqual: name] == NO)
    || (model[i].object && [model[i].object isEqual: object] == NO))
    {
      die("sent to an observer of something else");
    }
  if ([aSelector isEqual: @"received:"] == NO)
    {
      die("wrong selector");
    }
  if (!(mode & 2))
    {
      model[i].received++;
      return;
    }
  b = byte();
  if ((b & 7) == 1)
    {
      [NSException raise: NSPortTimeoutException format: @"timeout"];
    }
  else if ((b & 7) == 2)
    {
      [NSException raise: NSGenericException format: @"failed"];
    }
  else if ((b & 7) == 3 && depth < 4)
    {
      for (b >>= 3; b > 0 && left > 0; b--)
	{
	  operation();
	}
    }
  /* Still there? */
  if (number < 0 || connection == nil)
    {
      die("bad client");
    }
}
@end

@interface	GDNCServer (Fuzz)
- (id) fuzzInit;
- (void) fuzzCheck;
@end
@implementation	GDNCServer (Fuzz)
/* As -init, without registering with a name server. */
- (id) fuzzInit
{
  connections = NSCreateMapTable(NSObjectMapKeyCallBacks,
    NSNonOwnedPointerMapValueCallBacks, 0);
  allObservers = NSCreateHashTable(NSNonOwnedPointerHashCallBacks, 0);
  observersForNames = [NSMutableDictionary new];
  observersForObjects = [NSMutableDictionary new];
  pending = [NSMutableArray new];
  return self;
}
/* Once all the connections are lost. */
- (void) fuzzCheck
{
  if (delivering) die("delivering for ever");
  if (NSCountMapTable(connections)) die("connections left");
  if (NSCountHashTable(allObservers)) die("observers left");
  if ([pending count]) die("notifications pending");
  if ([observersForNames count] || [observersForObjects count])
    die("names or objects without observers are kept");
}
@end

static NSString *
string(unsigned b, NSString *prefix)
{
  if ((mode & 1) && b >= 0xf0)
    {
      switch (b & 3)
	{
	  case 0:	return (id)[NSNumber numberWithInt: 42];
	  case 1:	return AUTORELEASE((id)[FuzzDead new]);
	  case 2:	return (id)[NSArray arrayWithObject: @"x"];
	  default:	return [NSMutableString stringWithString: @"n1"];
	}
    }
  if ((b & 7) >= 4)
    {
      return nil;
    }
  return [NSString stringWithFormat: @"%@%u", prefix, b & 3];
}

static void
forget(int i)
{
  model[i].used = NO;
  DESTROY(model[i].name);
  DESTROY(model[i].object);
}

static void
forgetClient(int c)
{
  int	i;

  for (i = 0; i < NOBS; i++)
    {
      if (model[i].used && model[i].client == c) forget(i);
    }
  suspended[c] = NO;
  DESTROY(clients[c]);
}

static void
flush(int c)
{
  int	i;

  for (i = 0; i < NOBS; i++)
    {
      if (model[i].used && model[i].client == c)
	{
	  model[i].expected += model[i].queued;
	  model[i].queued = 0;
	}
    }
}

static BOOL
same(id a, id b)
{
  return a == b || [a isEqual: b];
}

static void
check(void)
{
  int	i;

  for (i = 0; i < NOBS; i++)
    {
      if (model[i].used && model[i].received != model[i].expected)
	{
	  fprintf(stderr, "observer %d (behavior %u) received %u of %u\n",
	    i + 1, model[i].behavior, model[i].received, model[i].expected);
	  die("wrong number of notifications");
	}
    }
}

static void
perform(unsigned op)
{
  int		c = (op >> 3) % (NCONN * NCLIENT);
  int		k = c / NCLIENT;
  FuzzClient	*client = AUTORELEASE(RETAIN(clients[c]));
  NSString	*name;
  NSString	*object;
  unsigned	b;
  int		i;

  switch (op & 7)
    {
      case 0:			/* Register, connecting first if needed. */
	if (conns[k] == nil)
	  {
	    conns[k] = [FuzzConnection new];
	    conns[k]->valid = YES;
	    [server connection: nil
	      shouldMakeNewConnection: (NSConnection*)conns[k]];
	  }
	if (client == nil)
	  {
	    client = AUTORELEASE([FuzzClient new]);
	    client->connection = RETAIN(conns[k]);
	    client->number = c;
	    [server registerClient: (id<GDNCClient>)client];
	    /* The server keeps it, as it does a proxy. */
	    clients[c] = RETAIN(client);
	  }
	else if (mode & 1)
	  {
	    [server registerClient: (id<GDNCClient>)client];
	  }
	break;

      case 1:			/* Observe.	*/
      case 2:
	b = byte();
	name = string(byte(), @"n");
	object = string(byte(), @"o");
	for (i = 0; i < NOBS && model[i].used; i++)
	  ;
	if (i == NOBS || client == nil || (name == nil && object == nil))
	  {
	    break;
	  }
	[server addObserver: i + 1
		   selector: @"received:"
		       name: name
		     object: object
	 suspensionBehavior: 1 + (b & 3)
			for: (id<GDNCClient>)client];
	if (clients[c] != client)
	  {
	    break;
	  }
	memset(&model[i], '\0', sizeof(model[i]));
	model[i].used = YES;
	model[i].client = c;
	model[i].behavior = 1 + (b & 3);
	model[i].name = [name copy];
	model[i].object = [object copy];
	break;

      case 3:			/* Post.	*/
      case 4:
	b = byte();
	name = string(byte(), @"n");
	object = string(byte(), @"o");
	if (name == nil && !(mode & 1))
	  {
	    break;
	  }
	if (exact)
	  {
	    /* Which clients get all that is waiting. */
	    BOOL	all[NCONN * NCLIENT] = { NO };

	    for (i = 0; i < NOBS; i++)
	      {
		observation	*o = &model[i];

		if (o->used == NO
		  || (o->name && !same(o->name, name))
		  || (o->object && !same(o->object, object)))
		  {
		    continue;
		  }
		if (suspended[o->client] == NO || (b & 1) || o->behavior == 4)
		  {
		    o->queued++;
		    all[o->client] = YES;
		  }
		else if (o->behavior == 2)
		  {
		    o->queued = 1;
		  }
		else if (o->behavior == 3)
		  {
		    o->queued++;
		  }
	      }
	    for (i = 0; i < NCONN * NCLIENT; i++)
	      {
		if (all[i]) flush(i);
	      }
	  }
	[server postNotificationName: name
			      object: object
			    userInfo: [NSData data]
		  deliverImmediately: (b & 1)
				 for: (id<GDNCClient>)client];
	break;

      case 5:			/* Stop observing.	*/
	b = byte();
	name = string(byte(), @"n");
	object = string(byte(), @"o");
	if (client == nil)
	  {
	    break;
	  }
	b = (b & 0x80) ? 0 : 1 + (b % NOBS);
	[server removeObserver: b
			  name: name
			object: object
			   for: (id<GDNCClient>)client];
	for (i = 0; i < NOBS && clients[c] == client; i++)
	  {
	    if (model[i].used && model[i].client == c
	      && (b == 0 || b == i + 1)
	      && (name == nil || same(name, model[i].name))
	      && (object == nil || same(object, model[i].object)))
	      {
		forget(i);
	      }
	  }
	break;

      case 6:			/* Suspend or resume.	*/
	b = byte();
	if (client == nil)
	  {
	    break;
	  }
	suspended[c] = (b & 1);
	if (exact && !(b & 1))
	  {
	    flush(c);
	  }
	[server setSuspended: (b & 1) for: (id<GDNCClient>)client];
	break;

      default:			/* Unregister, or lose the connection. */
	b = byte();
	if (conns[k] == nil)
	  {
	    break;
	  }
	if (b & 1)
	  {
	    if (client != nil)
	      {
		/* Nothing is sent by this. */
		[server unregisterClient: (id<GDNCClient>)client];
		forgetClient(c);
	      }
	  }
	else
	  {
	    FuzzConnection	*lost = AUTORELEASE(conns[k]);

	    conns[k] = nil;
	    for (i = k * NCLIENT; i < (k + 1) * NCLIENT; i++)
	      {
		forgetClient(i);
	      }
	    [lost invalidate];
	  }
	break;
    }
}

/* One request, in its own pool and with exceptions caught as they are
 * for those received by NSConnection. */
static void
operation(void)
{
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];
  int			i;

  depth++;
  NS_DURING
    {
      perform(byte());
    }
  NS_HANDLER
    {
      if (mode == 0)
	{
	  fprintf(stderr, "%s\n", [[localException description] UTF8String]);
	  die("a valid request raised an exception");
	}
    }
  NS_ENDHANDLER
  depth--;
  [pool drain];
  /* A connection dropped by the server. */
  for (i = 0; i < NCONN; i++)
    {
      if (conns[i] && conns[i]->valid == NO)
	{
	  int	c;

	  for (c = i * NCLIENT; c < (i + 1) * NCLIENT; c++)
	    {
	      forgetClient(c);
	    }
	  DESTROY(conns[i]);
	}
    }
  if (exact)
    {
      check();
    }
}

static void
fuzz_one(NSData *data)
{
  int	i;

  src = [data bytes];
  left = [data length];
  mode = byte() & 3;
  exact = (mode == 0) ? YES : NO;
  depth = 0;
  server = [[GDNCServer alloc] fuzzInit];
  while (left > 0)
    {
      operation();
    }
  mode &= 1;
  for (i = 0; i < NCONN; i++)
    {
      if (conns[i])
	{
	  FuzzConnection	*lost = conns[i];
	  int			c;

	  for (c = i * NCLIENT; c < (i + 1) * NCLIENT; c++)
	    {
	      forgetClient(c);
	    }
	  conns[i] = nil;
	  [lost invalidate];
	  RELEASE(lost);
	}
    }
  [server fuzzCheck];
  DESTROY(server);
}
