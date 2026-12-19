/* Helpers to test gdomap.
 *
 * The port gdomap uses is fixed when it is compiled, and only root can
 * use it: so include the program, for a free port chosen when the test is
 * started, and run it in a child process.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

#if	!defined(_WIN32)

#include <poll.h>
#include <sys/wait.h>

static unsigned short	testPort;	/* In host byte order.	*/

/* Not zero for the preprocessor, for which testPort is. */
#define	GDOMAP_PORT_OVERRIDE	(testPort + !testPort)
#define	main			gdomap_main
#pragma clang diagnostic ignored "-Wunused-function"
#pragma GCC diagnostic ignored "-Wunused-function"
#include "gdomap.c"
#undef	main

/* Fills 'a' with an IPv4 address ("127.0.0.1") and port. */
static void
testAddress(struct sockaddr_in *a, const char *h, unsigned short p)
{
  memset(a, '\0', sizeof(*a));
  a->sin_family = AF_INET;
  a->sin_addr.s_addr = inet_addr(h);
  a->sin_port = htons(p);
}

/* Returns a TCP socket listening on testPort, which is set if it is 0.
 * Accepting a connection fails if there is none for 10 seconds. */
static int
testListen(void)
{
  struct sockaddr_in	a;
  socklen_t		l = sizeof(a);
  int			s = socket(AF_INET, SOCK_STREAM, 0);
  int			on = 1;
  struct timeval	t = { 10, 0 };

  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof(t));
  setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));
  testAddress(&a, "127.0.0.1", testPort);
  if (bind(s, (struct sockaddr*)&a, sizeof(a)) < 0 || listen(s, 16) < 0
    || getsockname(s, (struct sockaddr*)&a, &l) < 0)
    {
      close(s);
      return -1;
    }
  testPort = ntohs(a.sin_port);
  return s;
}

/* Connects to gdomap, returns the socket or -1. */
static int
testConnect(void)
{
  struct sockaddr_in	a;
  struct timeval	t = { 10, 0 };
  int			s = socket(AF_INET, SOCK_STREAM, 0);

  testAddress(&a, "127.0.0.1", testPort);
  if (s >= 0 && connect(s, (struct sockaddr*)&a, sizeof(a)) < 0)
    {
      close(s);
      return -1;
    }
  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof(t));
  return s;
}

/* Fills in a request. */
static void
testRequest(gdo_req *r, int type, int ptype, int p, const char *name)
{
  memset(r, '\0', sizeof(*r));
  r->rtype = type;
  r->ptype = ptype;
  r->port = htonl(p);
  r->nsize = strlen(name);
  memcpy(r->name, name, r->nsize);
}

/* Sends a request by TCP and returns the port replied, or -1. */
static int
testAsk(int type, int p, const char *name)
{
  gdo_req	r;
  uint32_t	v = 0;
  int		s = testConnect();
  int		result = -1;

  if (s < 0)
    {
      return -1;
    }
  testRequest(&r, type, GDO_TCP_GDO, p, name);
  if (write(s, &r, sizeof(r)) == (ssize_t)sizeof(r)
    && recv(s, &v, 4, MSG_WAITALL) == 4)
    {
      result = (int)ntohl(v);
    }
  close(s);
  return result;
}

/* Runs gdomap with these arguments (up to a null one) in a child process
 * which may have no more than 'files' descriptors if that is not zero.
 * What it writes can be read from *output. */
static pid_t
testRun(int *output, int files, ...)
{
  char		*argv[16];
  int		argc = 0;
  int		p[2];
  pid_t		pid;
  va_list	ap;

  argv[argc++] = "gdomap";
  va_start(ap, files);
  while (argc < 15 && (argv[argc] = va_arg(ap, char*)) != 0)
    {
      argc++;
    }
  va_end(ap);
  argv[argc] = 0;
  if (pipe(p) < 0)
    {
      return -1;
    }
  fflush(stdout);
  fflush(stderr);
  pid = fork();
  if (pid == 0)
    {
      if (files > 0)
	{
	  struct rlimit	l;

	  getrlimit(RLIMIT_NOFILE, &l);
	  l.rlim_cur = files;
	  setrlimit(RLIMIT_NOFILE, &l);
	}
      alarm(60);		/* Never left running.	*/
      dup2(p[1], 1);
      dup2(p[1], 2);
      close(p[0]);
      close(p[1]);
      gdomap_main(argc, argv);
      _exit(0);
    }
  close(p[1]);
  *output = p[0];
  return pid;
}

/* Runs the name server, without probes, and waits until it replies. */
static pid_t
testServer(int *output, int files, const char *option)
{
  int	s = testListen();	/* Choose a port.	*/
  pid_t	pid;
  int	i;

  if (s < 0)
    {
      return -1;
    }
  close(s);
  pid = testRun(output, files, "-f", "-p", option, (char*)0);
  for (i = 0; pid > 0 && i < 500; i++)
    {
      int	c = testConnect();

      if (c >= 0)
	{
	  close(c);
	  return pid;
	}
      if (waitpid(pid, 0, WNOHANG) == pid)
	{
	  return -1;
	}
      usleep(10000);
    }
  return -1;
}

/* Is the server still running? */
static BOOL
testAlive(pid_t pid)
{
  return waitpid(pid, 0, WNOHANG) == 0 ? YES : NO;
}

/* All that a child process writes until it ends, as a string. */
static NSString *
testOutput(int output)
{
  NSMutableData	*d = [NSMutableData data];
  char		b[4096];
  ssize_t	n;

  while ((n = read(output, b, sizeof(b))) > 0)
    {
      [d appendBytes: b length: n];
    }
  close(output);
  return AUTORELEASE([[NSString alloc] initWithData: d
    encoding: NSISOLatin1StringEncoding]);
}

/* Waits for the end of a child process: its exit status, or the signal
 * which killed it, negated. */
static int
testWait(pid_t pid)
{
  int	status = 0;

  waitpid(pid, &status, 0);
  return WIFSIGNALED(status) ? -WTERMSIG(status) : WEXITSTATUS(status);
}

static void
testStop(pid_t pid, int output)
{
  kill(pid, SIGKILL);
  waitpid(pid, 0, 0);
  close(output);
}

#endif
