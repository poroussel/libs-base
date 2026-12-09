/* Shared driver for fuzz_socketport and fuzz_messageport: what a
 * Distributed Objects server does with the bytes a peer sends on a
 * connection, before NSPortCoder sees them.
 *
 * The harness listens with a real port scheduled in the run loop,
 * connects to it, sends the input on that connection (as much as the
 * socket takes at each pass, so that inputs larger than the socket
 * buffers work), closes its sending side, and runs the run loop until
 * the port closes the connection, which it does at the end of the data
 * or when it rejects it.  The port reads items (GSPortItemHeader:
 * type and length), the initial port item that tells who connects,
 * message headers and data and port items, and hands each complete
 * message to its delegate.  The delegate here decodes the message
 * with an NSPortCoder, as NSConnection does.
 *
 * An exception that leaves the run loop aborts: in a server it would
 * leave -[NSRunLoop run] and end the program, so a peer that can cause
 * one can stop the server.  A connection the port does not close after
 * the end of the data aborts too (the handle would never be freed).
 *
 * Each harness defines fuzz_port_setup(), which returns the listening
 * port, and fuzz_port_connect(), which returns a connected socket.
 */
#include "fuzz_common.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static NSPort	*fuzz_port_setup(void);
static int	fuzz_port_connect(NSPort *port);

@interface FuzzPortDelegate : NSObject
@end

@implementation FuzzPortDelegate
- (void) handlePortMessage: (NSPortMessage*)m
{
  NSArray	*c = [m components];
  NSUInteger	i;

  [m msgid];
  for (i = 0; i < [c count]; i++)
    {
      id	o = [c objectAtIndex: i];

      if ([o isKindOfClass: [NSData class]])
	[o length];
      else
	[o description];
    }
  if ([c count] > 0 && [[c objectAtIndex: 0] isKindOfClass: [NSData class]])
    {
      NSPort		*r = [m receivePort];
      NSPort		*s = [m sendPort];
      NSPortCoder	*coder = nil;

      NS_DURING
	{
	  coder = [[[NSPortCoder alloc]
	    initWithReceivePort: r
		       sendPort: (s == nil ? r : s)
		     components: c] autorelease];
	  for (i = 0; i < 4; i++)
	    [[coder decodeObject] description];
	}
      NS_HANDLER
	{
	}
      NS_ENDHANDLER
    }
}
@end

/* The most run loop passes for one input before deciding that the port
 * will not close the connection (each pass waits at most 10ms).
 */
#define	FUZZ_PORT_PASSES	500

static void
fuzz_one(NSData *data)
{
  static NSPort		*port = nil;
  static NSRunLoop	*loop = nil;
  const char		*bytes = [data bytes];
  NSUInteger		len = [data length];
  NSUInteger		off = 0;
  BOOL			shut = NO;
  BOOL			closed = NO;
  int			passes;
  int			fd;

  if (port == nil)
    {
      port = [fuzz_port_setup() retain];
      if (port == nil)
	{
	  fprintf(stderr, "fuzz_port: unable to create the listening port\n");
	  abort();
	}
      [port setDelegate: [FuzzPortDelegate new]];
      loop = [[NSRunLoop currentRunLoop] retain];
      [loop addPort: port forMode: NSDefaultRunLoopMode];
    }

  fd = fuzz_port_connect(port);
  if (fd < 0)
    {
      perror("fuzz_port: connect");
      abort();
    }

  for (passes = 0; passes < FUZZ_PORT_PASSES && closed == NO; passes++)
    {
      NSAutoreleasePool	*arp = [NSAutoreleasePool new];

      if (off < len)
	{
	  ssize_t	n = send(fd, bytes + off, len - off,
	    MSG_DONTWAIT | MSG_NOSIGNAL);

	  if (n > 0)
	    off += n;
	  else if (n < 0 && errno != EAGAIN && errno != EINTR)
	    closed = YES;	/* The port closed the connection.	*/
	}
      if (off == len && shut == NO)
	{
	  shutdown(fd, SHUT_WR);
	  shut = YES;
	}

      NS_DURING
	{
	  [loop runMode: NSDefaultRunLoopMode
	     beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.01]];
	}
      NS_HANDLER
	{
	  fprintf(stderr, "fuzz_port: exception left the run loop: %s: %s\n",
	    [[localException name] UTF8String],
	    [[localException reason] UTF8String]);
	  abort();
	}
      NS_ENDHANDLER

      if (closed == NO)
	{
	  char		b[256];
	  ssize_t	n;

	  /* Read whatever the port sends; end of file once it has
	   * closed the connection.
	   */
	  while ((n = recv(fd, b, sizeof(b), MSG_DONTWAIT)) > 0)
	    ;
	  if (n == 0 || (errno != EAGAIN && errno != EINTR))
	    closed = YES;
	}
      [arp drain];
    }
  close(fd);
  if (closed == NO)
    {
      fprintf(stderr, "fuzz_port: the port did not close the connection"
	" after the end of the data\n");
      abort();
    }
}
