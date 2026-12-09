/* NSSocketPort: the data a remote peer sends on a TCP connection to a
 * Distributed Objects server (see fuzz_port.h).  The port listens on
 * 127.0.0.1 only.
 *
 * Port items name a host, which the port looks up with NSHost.  So
 * that inputs do not cause DNS queries (slow, and not reproducible),
 * +[NSHost hostWithName:] and +[NSHost hostWithAddress:] are replaced
 * here by functions returning the host for 127.0.0.1.
 */
#include "fuzz_port.h"
#include <netinet/in.h>
#include <arpa/inet.h>
#include <objc/runtime.h>

static NSHost	*fuzzHost = nil;

static id
fuzzHostLookup(id cls, SEL sel, NSString *nameOrAddress)
{
  return fuzzHost;
}

static NSPort *
fuzz_port_setup(void)
{
  fuzzHost = [[NSHost hostWithAddress: @"127.0.0.1"] retain];
  method_setImplementation(
    class_getClassMethod([NSHost class], @selector(hostWithName:)),
    (IMP)fuzzHostLookup);
  method_setImplementation(
    class_getClassMethod([NSHost class], @selector(hostWithAddress:)),
    (IMP)fuzzHostLookup);
  return [NSSocketPort portWithNumber: 0
			       onHost: fuzzHost
			 forceAddress: @"127.0.0.1"
			     listener: YES];
}

static int
fuzz_port_connect(NSPort *port)
{
  struct sockaddr_in	sin;
  int			fd = socket(AF_INET, SOCK_STREAM, 0);

  if (fd < 0)
    return -1;
  memset(&sin, 0, sizeof(sin));
  sin.sin_family = AF_INET;
  sin.sin_port = htons([(NSSocketPort*)port portNumber]);
  sin.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (connect(fd, (struct sockaddr*)&sin, sizeof(sin)) < 0)
    {
      close(fd);
      return -1;
    }
  return fd;
}
