/* gdomap: the interfaces may be read from more than one file. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("interfaces")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  NSString		*path;
  NSMutableString	*lines = [NSMutableString string];
  int			i;
  pid_t			pid;

  for (i = 1; i < 200; i++)
    {
      [lines appendFormat: @"10.0.0.%d 255.255.255.0\n", i];
    }
  path = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [[NSProcessInfo processInfo] globallyUniqueString]];
  [lines writeToFile: path atomically: NO
    encoding: NSASCIIStringEncoding error: 0];

  /* Each file adds the loopback interface, then those it has. */
  fflush(stdout);
  fflush(stderr);
  pid = fork();
  if (pid == 0)
    {
      const char	*name = [path fileSystemRepresentation];

      load_iface(name);
      load_iface(name);
      if (interfaces != 400)
	{
	  _exit(1);
	}
      for (i = 0; i < 400; i++)
	{
	  uint32_t	a = (i % 200) ? 0x0a000000 + (i % 200) : 0x7f000001;

	  if (ntohl(addr[i].s_addr) != a
	    || ntohl(mask[i].s_addr) != 0xffffff00)
	    {
	      _exit(2);
	    }
	}
      _exit(0);
    }
  PASS(0 == testWait(pid), "the interfaces of two files are all there")
  [[NSFileManager defaultManager] removeFileAtPath: path handler: nil];
#endif
  END_SET("interfaces")
  return 0;
}
