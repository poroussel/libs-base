/* gdomap: the list of names, which may be large, is not sent to the (maybe forged)
 * address of a datagram. */
#import "gdomap_test.h"

int
main(void)
{
  START_SET("datagram")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  struct sockaddr_in	a;
  struct pollfd		p;
  gdo_req		r;
  char			b[1000];
  int			output;
  int			s;
  pid_t			pid;

  /* Any address but the one gdomap takes as that of the local host. */
  s = socket(AF_INET, SOCK_DGRAM, 0);
  testAddress(&a, "127.0.0.2", 0);
  if (bind(s, (struct sockaddr*)&a, sizeof(a)) < 0)
    {
      SKIP("no other loopback address")
    }
  pid = testServer(&output, 0, 0);
  PASS(pid > 0, "gdomap is started")
  testAddress(&a, "127.0.0.1", testPort);
  p.fd = s;
  p.events = POLLIN;

  testRequest(&r, GDO_NAMES, 0, 0, "");
  sendto(s, &r, sizeof(r), 0, (struct sockaddr*)&a, sizeof(a));
  testRequest(&r, GDO_LOOKUP, GDO_TCP_GDO, 0, "12345678");
  sendto(s, &r, sizeof(r), 0, (struct sockaddr*)&a, sizeof(a));
  /* The names would come first. */
  PASS(poll(&p, 1, 10000) == 1 && recv(s, b, sizeof(b), 0) == 4,
    "a name can be looked up with a datagram")
  PASS(poll(&p, 1, 200) == 0, "the names are not sent in a datagram")
  PASS(0 == testAsk(GDO_NAMES, 0, ""), "the names are sent by TCP")
  testStop(pid, output);
  close(s);
#endif
  END_SET("datagram")
  return 0;
}
