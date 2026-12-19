/* gdomap: idle connections must neither stop the service nor write outside the
 * sets of descriptors used with select(). */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("connections")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  struct rlimit	l;
  int		limits[2] = { 64, FD_SETSIZE + 512 };
  int		t;

  signal(SIGPIPE, SIG_IGN);
  getrlimit(RLIMIT_NOFILE, &l);
  l.rlim_cur = FD_SETSIZE + 512;
  if (l.rlim_max != RLIM_INFINITY && l.rlim_max < l.rlim_cur)
    {
      SKIP("not enough file descriptors")
    }
  setrlimit(RLIMIT_NOFILE, &l);
  for (t = 0; t < 2; t++)
    {
      int	n = (t == 0) ? 100 : FD_SETSIZE + 200;
      int	*s = malloc(n * sizeof(int));
      int	output;
      int	i;
      pid_t	pid = testServer(&output, limits[t], 0);

      PASS(pid > 0, "gdomap is started with %d descriptors", limits[t])
      for (i = 0; i < n; i++)
	{
	  s[i] = testConnect();
	  if (i % 8 == 7)
	    {
	      usleep(2000);	/* Let gdomap accept them.	*/
	    }
	}
      PASS(0 == testAsk(GDO_LOOKUP, 0, "unknown"),
	"a request is served with %d idle connections", n)
      for (i = 0; i < n; i++)
	{
	  close(s[i]);
	}
      PASS(0 == testAsk(GDO_LOOKUP, 0, "unknown"),
	"a request is served once %d connections are closed", n)
      testStop(pid, output);
      free(s);
    }
#endif
  END_SET("connections")
  return 0;
}
