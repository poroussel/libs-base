/* The observer named by gdnc in a notification is an address: the center must
 * not use it unless it is that of one of its observers, for the notification
 * and selector received.  It may have been removed, and deallocated, after
 * gdnc sent the notification.
 *
 * The test runs its own gdnc in a private temporary directory, which is
 * where NSMessagePort keeps its names, so it never touches the gdnc of
 * the user running it.  Set GDNC to the gdnc binary to use (default: gdnc
 * in PATH).
 */
#import "Testing.h"
#import <Foundation/Foundation.h>

#if	!defined(_WIN32)
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

@interface	NSDistributedNotificationCenter (Private)
/* What gdnc calls. */
- (void) postNotificationName: (NSString*)name
		       object: (NSString*)object
		     userInfo: (NSData*)info
		     selector: (NSString*)aSelector
			   to: (uint64_t)observer;
@end

@interface	Observer : NSObject
{
@public
  unsigned	received;
  unsigned	others;
}
@end

@implementation	Observer
- (void) received: (NSNotification*)n
{
  received++;
}
- (void) other: (id)o
{
  others++;
}
@end

static void
notify(Observer *o, NSString *name, NSString *selector)
{
  [[NSDistributedNotificationCenter defaultCenter]
    postNotificationName: name
		  object: nil
		userInfo: [NSArchiver archivedDataWithRootObject: nil]
		selector: selector
		      to: (uint64_t)(uintptr_t)o];
}

/* NSMessagePort reads TEMP/TMP once at start-up, so a private directory
 * has to be in place before the process starts: re-execute with one.
 */
static void
usePrivateTemporaryDirectory(char **argv)
{
  char	dir[] = "/tmp/staleObserver.XXXXXX";

  if (getenv("STALE_OBSERVER_TMP") != NULL)
    {
      return;
    }
  if (mkdtemp(dir) == NULL)
    {
      fprintf(stderr, "mkdtemp: %s\n", strerror(errno));
      exit(1);
    }
  setenv("STALE_OBSERVER_TMP", dir, 1);
  setenv("TEMP", dir, 1);
  setenv("TMP", dir, 1);
  execv(argv[0], argv);
  fprintf(stderr, "execv %s: %s\n", argv[0], strerror(errno));
  exit(1);
}
#endif

int
main(int argc, char **argv)
{
#if	!defined(_WIN32)
  usePrivateTemporaryDirectory(argv);
#endif
  START_SET("stale observers")
#if	defined(_WIN32)
    SKIP("fork() is not available")
#else
    NSDistributedNotificationCenter	*dnc;
    Observer		*a = AUTORELEASE([Observer new]);
    Observer		*b = AUTORELEASE([Observer new]);
    NSDate		*limit;
    pid_t		server;
    char		cmd[256];

    /* Never run against the gdnc of the user running the test. */
    if ([NSTemporaryDirectory() isEqual: [NSString stringWithUTF8String:
      getenv("STALE_OBSERVER_TMP")]] == NO)
      {
	fprintf(stderr, "private temporary directory not in use: %s\n",
	  [NSTemporaryDirectory() UTF8String]);
	exit(1);
      }
    server = fork();
    if (server == 0)
      {
	const char	*gdnc = getenv("GDNC") ? getenv("GDNC") : "gdnc";

	alarm(60);
	execlp(gdnc, gdnc, "--no-fork", (char*)NULL);
	_exit(127);
      }
    limit = [NSDate dateWithTimeIntervalSinceNow: 10.0];
    while ([[NSMessagePortNameServer sharedInstance]
      portForName: @"GDNCServer"] == nil && [limit timeIntervalSinceNow] > 0)
      {
	[NSThread sleepForTimeInterval: 0.05];
      }

    dnc = [NSDistributedNotificationCenter defaultCenter];
    [dnc addObserver: a selector: @selector(received:) name: @"GSStaleTest"
      object: nil];
    notify(a, @"GSStaleTest", @"received:");
    PASS(a->received == 1, "an observer is sent a notification")
    notify(b, @"GSStaleTest", @"received:");
    PASS(b->received == 0, "an object which is not an observer is not used")
    notify(a, @"GSStaleTest", @"other:");
    PASS(a->others == 0, "a method which was not given is not called")
    notify(a, @"GSStaleOther", @"received:");
    PASS(a->received == 1, "a notification which is not observed is not sent")
    [dnc removeObserver: nil name: @"GSStaleTest" object: nil];
    notify(a, @"GSStaleTest", @"received:");
    PASS(a->received == 1, "an observer which was removed is not used")

    [dnc addObserver: b selector: @selector(received:) name: @"GSStaleTest"
      object: nil];
    [dnc postNotificationName: @"GSStaleTest" object: nil userInfo: nil
      deliverImmediately: YES];
    limit = [NSDate dateWithTimeIntervalSinceNow: 10.0];
    while (b->received == 0 && [limit timeIntervalSinceNow] > 0)
      {
	[[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
	  beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
      }
    PASS(b->received == 1 && a->received == 1,
      "a notification posted is received by the observer left")

    kill(server, SIGKILL);
    waitpid(server, NULL, 0);
    snprintf(cmd, sizeof(cmd), "rm -rf '%s'", getenv("STALE_OBSERVER_TMP"));
    (void)system(cmd);
#endif
  END_SET("stale observers")
  return 0;
}
