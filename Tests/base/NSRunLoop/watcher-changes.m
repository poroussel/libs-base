/*
 * The poll() based run loop keeps a table, shared by the contexts of a
 * loop, giving the position of each watched descriptor in the array it
 * passes to poll(); the table is not cleared between polls.  Check that
 * the right watchers fire when the set of watched descriptors changes
 * from one pass to the next (with low and high descriptor numbers, and
 * descriptors watched for reading and writing), and when a handler runs
 * the loop in another mode.  The descriptors are non-blocking, so that
 * a watcher called without an event finds nothing to read.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <fcntl.h>
#include <unistd.h>

#define	PIPES	12

@interface Counter : NSObject <RunLoopEvents>
{
@public
  int		reads[PIPES];
  int		writes;
  int		bad;
  int		*fds;		// Read ends, by pipe number
  NSString	*nestedMode;	// Mode to run when the first read fires
  int		nestedFd;	// Readable descriptor watched in nestedMode
  int		nestedReads;
}
@end

@implementation Counter
- (void) receivedEvent: (void*)data
		  type: (RunLoopEventType)type
		 extra: (void*)extra
	       forMode: (NSString*)mode
{
  int	fd = (int)(intptr_t)data;
  int	i;
  char	c;

  if (type == ET_WDESC)
    {
      writes++;
      return;
    }
  if (fd == nestedFd && [mode isEqual: nestedMode])
    {
      if (read(fd, &c, 1) == 1)
	nestedReads++;
      return;
    }
  for (i = 0; i < PIPES; i++)
    {
      if (fds[i] == fd)
	{
	  if (read(fd, &c, 1) == 1)
	    {
	      reads[i]++;
	    }
	  else
	    {
	      bad++;
	    }
	  if (nestedMode != nil && nestedReads == 0
	    && [mode isEqual: NSDefaultRunLoopMode])
	    {
	      NSDate	*limit = [NSDate dateWithTimeIntervalSinceNow: 1.0];

	      while (nestedReads == 0 && [limit timeIntervalSinceNow] > 0)
		{
		  [[NSRunLoop currentRunLoop] runMode: nestedMode
		    beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
		}
	    }
	  return;
	}
    }
  bad++;
}
@end

static int	readFds[PIPES];
static int	writeFds[PIPES];

static void
watchSet(NSRunLoop *rl, Counter *c, unsigned mask, BOOL add)
{
  int	i;

  for (i = 0; i < PIPES; i++)
    {
      if (mask & (1 << i))
	{
	  if (add)
	    {
	      [rl addEvent: (void*)(intptr_t)readFds[i] type: ET_RDESC
		   watcher: c forMode: NSDefaultRunLoopMode];
	    }
	  else
	    {
	      [rl removeEvent: (void*)(intptr_t)readFds[i] type: ET_RDESC
		      forMode: NSDefaultRunLoopMode all: YES];
	    }
	}
    }
}

/* Watch the pipes in mask, make those in ready readable, run until
 * their watchers have fired, and check that exactly those fired.
 */
static BOOL
runRound(NSRunLoop *rl, Counter *c, unsigned mask, unsigned ready)
{
  NSDate	*limit = [NSDate dateWithTimeIntervalSinceNow: 1.0];
  BOOL		ok = YES;
  int		i;

  memset(c->reads, 0, sizeof(c->reads));
  c->bad = 0;
  watchSet(rl, c, mask, YES);
  for (i = 0; i < PIPES; i++)
    {
      if (ready & (1 << i))
	{
	  write(writeFds[i], "x", 1);
	}
    }
  for (;;)
    {
      BOOL	done = YES;

      [rl runMode: NSDefaultRunLoopMode
       beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
      for (i = 0; i < PIPES; i++)
	{
	  if ((ready & mask & (1 << i)) && c->reads[i] == 0)
	    {
	      done = NO;
	    }
	}
      if (done || [limit timeIntervalSinceNow] <= 0)
	{
	  break;
	}
    }
  for (i = 0; i < PIPES; i++)
    {
      int	expected = (ready & mask & (1 << i)) ? 1 : 0;

      if (c->reads[i] != expected)
	{
	  ok = NO;
	}
      /* Drain pipes which were made readable but not watched.  */
      if ((ready & (1 << i)) && !(mask & (1 << i)))
	{
	  char	ch;

	  read(readFds[i], &ch, 1);
	}
    }
  watchSet(rl, c, mask, NO);
  return ok && c->bad == 0;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSRunLoop		*rl = [NSRunLoop currentRunLoop];
  Counter		*c = AUTORELEASE([Counter new]);
  unsigned		masks[] = { 0xfff, 0x001, 0x800, 0x555, 0xaaa,
				    0x0f0, 0xf0f, 0x003, 0xc00, 0xfff };
  unsigned		n;
  BOOL			ok;
  int			sv[2];
  int			i;

  for (i = 0; i < PIPES; i++)
    {
      int	p[2];

      pipe(p);
      writeFds[i] = p[1];
      /* Use high descriptor numbers for some of the pipes, so that the
       * position table has to grow while pipes are added and removed.
       */
      if (i % 3 == 2)
	{
	  int	high = 2000 + 700 * i;

	  if (dup2(p[0], high) == high)
	    {
	      close(p[0]);
	      p[0] = high;
	    }
	}
      readFds[i] = p[0];
      fcntl(p[0], F_SETFL, fcntl(p[0], F_GETFL) | O_NONBLOCK);
    }
  c->fds = readFds;

  START_SET("changing watchers")

  ok = YES;
  for (n = 0; n < sizeof(masks)/sizeof(*masks); n++)
    {
      if (!runRound(rl, c, masks[n], 0xfff))
	{
	  ok = NO;
	}
      if (!runRound(rl, c, masks[n], masks[(n + 3) % 10] & 0x5a5))
	{
	  ok = NO;
	}
    }
  PASS(ok, "the right watchers fire as the watched descriptors change")

  END_SET("changing watchers")

  START_SET("one descriptor watched for reading and writing")

  socketpair(AF_UNIX, SOCK_STREAM, 0, sv);
  fcntl(sv[0], F_SETFL, fcntl(sv[0], F_GETFL) | O_NONBLOCK);
  [rl addEvent: (void*)(intptr_t)sv[0] type: ET_WDESC watcher: c
       forMode: NSDefaultRunLoopMode];
  c->writes = 0;
  ok = runRound(rl, c, 0x249, 0x041);
  PASS(ok && c->writes > 0,
    "read watchers fire next to a write watcher of another descriptor")
  readFds[0] = sv[0];	// Pipe 0 is now the socket
  writeFds[0] = sv[1];
  c->writes = 0;
  ok = runRound(rl, c, 0x007, 0x001);
  PASS(ok && c->writes > 0,
    "read and write watchers of one descriptor both fire")
  [rl removeEvent: (void*)(intptr_t)sv[0] type: ET_WDESC
	  forMode: NSDefaultRunLoopMode all: YES];

  END_SET("one descriptor watched for reading and writing")

  START_SET("nested run in another mode")
  {
    int		p[2];
    NSString	*other = @"GSTestNestedMode";

    pipe(p);
    fcntl(p[0], F_SETFL, fcntl(p[0], F_GETFL) | O_NONBLOCK);
    c->nestedMode = other;
    c->nestedFd = p[0];
    c->nestedReads = 0;
    [rl addEvent: (void*)(intptr_t)p[0] type: ET_RDESC watcher: c
	 forMode: other];
    /* Also watch a descriptor of the outer mode in the nested mode.  */
    [rl addEvent: (void*)(intptr_t)readFds[4] type: ET_RDESC watcher: c
	 forMode: other];
    write(p[1], "x", 1);
    ok = runRound(rl, c, 0xff0, 0x0f0);
    PASS(c->nestedReads == 1, "a watcher fires in the nested run")
    PASS(ok, "the outer watchers fire before and after the nested run")
    ok = runRound(rl, c, 0x00f, 0x00f);
    PASS(ok, "the outer watchers still fire in the next passes")
    c->nestedMode = nil;
    [rl removeEvent: (void*)(intptr_t)p[0] type: ET_RDESC
	    forMode: other all: YES];
    [rl removeEvent: (void*)(intptr_t)readFds[4] type: ET_RDESC
	    forMode: other all: YES];
    close(p[0]);
    close(p[1]);
  }
  END_SET("nested run in another mode")

  [arp release];
  return 0;
}
