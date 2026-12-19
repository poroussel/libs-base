/* gdomap: gdomap -S prints the servers received from another one. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("servers")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  int		l = testListen();
  int		output;
  int		c;
  pid_t		pid;
  gdo_req	r;
  unsigned char	b[12] = { 0, 0, 0, 2, 10, 1, 2, 3, 10, 4, 5, 6 };
  NSString	*text;

  PASS(l >= 0, "a server is ready")
  pid = testRun(&output, 0, "-M", "127.0.0.1", "-S", (char*)0);
  c = accept(l, 0, 0);
  recv(c, &r, sizeof(r), MSG_WAITALL);
  write(c, b, sizeof(b));
  close(c);
  text = testOutput(output);
  PASS(0 == testWait(pid), "gdomap -S succeeds")
  PASS_EQUAL(text, @"Known servers are -\n  10.1.2.3\n  10.4.5.6\n",
    "all the servers are printed, and nothing else")
  close(l);
#endif
  END_SET("servers")
  return 0;
}
