/* gdomap: a name in the log must end where it does. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("log")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  NSString	*text;
  int		output;
  pid_t		pid = testServer(&output, 0, "-ddd");

  PASS(pid > 0, "gdomap is started")
  /* With a length such that nothing but the end of the memory allocated
   * for it follows the name. */
  PASS(4321 == testAsk(GDO_REGISTER, 4321, "abcdefghijklmnopqrstuvwx"),
    "a name is registered")
  PASS(4321 == testAsk(GDO_UNREG, 4321, ""), "it is removed by its port")
  kill(pid, SIGKILL);
  text = testOutput(output);
  testWait(pid);
  PASS([text rangeOfString:
    @"Found port 4321 with name abcdefghijklmnopqrstuvwx\n"].length > 0,
    "the name is logged without anything else")
#endif
  END_SET("log")
  return 0;
}
