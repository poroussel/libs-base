/* gdomap: an illegal request after others were served must not free the
 * buffer of a reply already sent. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("illegal")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  gdo_req	good;
  gdo_req	bad;
  int		s[4];
  int		output;
  int		round;
  int		i;
  pid_t		pid = testServer(&output, 0, 0);

  PASS(pid > 0, "gdomap is started")
  testRequest(&good, GDO_LOOKUP, GDO_TCP_GDO, 0, "unknown");
  testRequest(&bad, GDO_LOOKUP, 0xff, 0, "unknown");
  for (round = 0; round < 50 && testAlive(pid); round++)
    {
      /* Stopped, so that it finds all the requests at the same time. */
      for (i = 0; i < 4; i++)
	{
	  s[i] = testConnect();
	}
      usleep(2000);
      kill(pid, SIGSTOP);
      for (i = 0; i < 4; i++)
	{
	  write(s[i], (round % 2) && i > 0 ? &bad : &good, sizeof(good));
	}
      kill(pid, SIGCONT);
      for (i = 0; i < 4; i++)
	{
	  uint32_t	v;

	  recv(s[i], &v, 4, MSG_WAITALL);
	  close(s[i]);
	}
    }
  PASS(testAlive(pid), "gdomap survives illegal requests")
  PASS(0 == testAsk(GDO_LOOKUP, 0, "unknown"), "gdomap still replies")
  testStop(pid, output);
#endif
  END_SET("illegal")
  return 0;
}
