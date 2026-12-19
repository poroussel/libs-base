/* gdomap: a name too long is refused, not registered or looked up truncated. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("length")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  NSString	*text;
  char		name[300];
  int		output;
  int		out;
  pid_t		pid = testServer(&output, 0, 0);
  pid_t		client;

  PASS(pid > 0, "gdomap is started")
  /* 299 characters: 43 when the length is stored in a byte. */
  memset(name, 'n', sizeof(name));
  name[43] = '\0';
  PASS(4321 == testAsk(GDO_REGISTER, 4321, name), "a name is registered")
  name[43] = 'n';
  name[299] = '\0';
  client = testRun(&out, 0, "-M", "127.0.0.1", "-P", "4322", "-U", name,
    (char*)0);
  text = testOutput(out);
  testWait(client);
  PASS([text rangeOfString: @"too large"].length > 0,
    "a name of 299 characters is refused")
  name[43] = '\0';
  PASS(4321 == testAsk(GDO_REGISTER, 4321, name)
    && 4321 == testAsk(GDO_UNREG, 0, name),
    "the name with the start of it is still there")
  testStop(pid, output);
#endif
  END_SET("length")
  return 0;
}
