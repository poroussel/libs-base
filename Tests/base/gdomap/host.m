/* gdomap: an unknown host is reported. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("host")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  NSString	*text;
  int		output;
  pid_t		pid;

  /* Not a valid name: refused without asking any server. */
  pid = testRun(&output, 0, "-M", "a..b", "-L", "name", (char*)0);
  text = testOutput(output);
  PASS(testWait(pid) >= 0, "looking up a name on an unknown host")
  PASS([text rangeOfString: @"'a..b') failed: "].length > 0,
    "the unknown host is reported")

  pid = testRun(&output, 0, "-M", "a..b", "-N", (char*)0);
  text = testOutput(output);
  PASS(testWait(pid) >= 0, "listing the names of an unknown host")
  PASS([text rangeOfString: @"'a..b') failed: "].length > 0
    && [text rangeOfString: @"Unknown error"].length == 0,
    "the unknown host is reported, with the reason")
#endif
  END_SET("host")
  return 0;
}
