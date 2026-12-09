/* NSMessagePort: the data a local process sends on a Unix domain
 * socket connection to a Distributed Objects server (see fuzz_port.h).
 * The listening socket is created by +[NSMessagePort new] in the
 * temporary directory.
 */
#include "fuzz_port.h"
#include <sys/un.h>

@interface NSMessagePort (FuzzPrivate)
- (const unsigned char *) _name;
@end

static NSPort *
fuzz_port_setup(void)
{
  return [[NSMessagePort new] autorelease];
}

static int
fuzz_port_connect(NSPort *port)
{
  struct sockaddr_un	sun;
  const char		*path = (const char*)[(NSMessagePort*)port _name];
  int			fd = socket(AF_UNIX, SOCK_STREAM, 0);

  if (fd < 0)
    return -1;
  if (path == NULL || strlen(path) >= sizeof(sun.sun_path))
    {
      close(fd);
      errno = ENAMETOOLONG;
      return -1;
    }
  memset(&sun, 0, sizeof(sun));
  sun.sun_family = AF_UNIX;
  strcpy(sun.sun_path, path);
  if (connect(fd, (struct sockaddr*)&sun, sizeof(sun)) < 0)
    {
      close(fd);
      return -1;
    }
  return fd;
}
