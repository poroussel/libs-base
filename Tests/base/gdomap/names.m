/* gdomap: gdomap -N must not print what follows a truncated list of names. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("names")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  int		l = testListen();
  int		output;
  int		c;
  pid_t		pid;
  gdo_req	r;
  /* The second name is 200 bytes long, but only 3 are there. */
  unsigned char	b[16] = { 0, 0, 0, 12, 5, 0x11, 'a', 'l', 'p', 'h', 'a',
    200, 0x11, 'x', 'y', 'z' };
  NSString	*text;

  PASS(l >= 0, "a server is ready")
  pid = testRun(&output, 0, "-M", "127.0.0.1", "-N", (char*)0);
  c = accept(l, 0, 0);
  recv(c, &r, sizeof(r), MSG_WAITALL);
  write(c, b, sizeof(b));
  close(c);
  text = testOutput(output);
  PASS(0 == testWait(pid), "gdomap -N succeeds")
  PASS([text rangeOfString: @"  alpha\n"].length > 0, "a name is printed")
  PASS([text rangeOfString: @"xyz"].length == 0,
    "a truncated name is not printed")
  close(l);
#endif
  END_SET("names")
  return 0;
}
