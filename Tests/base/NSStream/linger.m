/* The GSTcpLinger property of a stream must be used. */
#import "stream_test.h"

int
main()
{
  START_SET("GSTcpLinger")
#if	defined(_WIN32)
  SKIP("uses BSD sockets")
#else
  int			port;
  int			l = listenOn(&port);
  int			fd;
  BOOL			found = NO;
  Counter		*c = AUTORELEASE([Counter new]);

  [c connect: port];
  [c schedule];
  [c set: @"7" for: @"GSTcpLinger"];
  [c->ip open];
  for (fd = 3; fd < 100 && NO == found; fd++)
    {
      struct linger	v = { 0, 0 };
      socklen_t		len = sizeof(v);

      if (getsockopt(fd, SOL_SOCKET, SO_LINGER, &v, &len) == 0
	&& v.l_onoff == 1 && v.l_linger == 7)
	{
	  found = YES;
	}
    }
  PASS(found, "the value given is used")
  close(l);
#endif
  END_SET("GSTcpLinger")
  return 0;
}
