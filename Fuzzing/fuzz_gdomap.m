/* The gdomap name server (Tools/gdomap.c), with the system calls it uses
 * replaced by the functions below: no socket is opened, and the time, the
 * names registered and the network interfaces only depend on the input.
 *
 * The first byte selects what is run:
 *   bit 0  the program as a client (-N, -S, -L, -R, -U): the rest is what
 *          the name server answers, each connection taking a length byte and
 *          8 times as many bytes, to which the end of the input is added
 *          when the length is 255
 *   bit 1  (server) the interfaces (-a) and the hosts to probe (-c) are read
 *          from the input: two zero terminated texts
 *   bit 2  log everything (-d -d -d)
 *   bit 3  (server) descriptors are numbered from just under FD_SETSIZE
 *   bit 4  (server) a host with many interfaces on the same network
 *   bit 5  do not send probes (-p)
 * The rest is, for the server, a sequence of operations, see script().
 */
#include "config.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <inttypes.h>
#include <unistd.h>
#include <setjmp.h>
#include <errno.h>
#include <fcntl.h>
#include <time.h>
#include <ctype.h>
#include <limits.h>
#include <netdb.h>
#include <signal.h>
#include <pwd.h>
#include <grp.h>
#include <getopt.h>
#include <syslog.h>
#include <sys/types.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/file.h>
#include <sys/ioctl.h>
#include <netinet/in.h>
#include <net/if.h>
#include <arpa/inet.h>

#define	NFDS	(FD_SETSIZE + 64)

typedef struct {
  int			open;
  int			eof;		/* Closed by the other end.	*/
  int			wmode;		/* How writing behaves.		*/
  unsigned char		in[1200];	/* What the other end sent.	*/
  size_t		inlen;
  size_t		inpos;
  unsigned char		*big;		/* Instead of in[], for clients.*/
} vfd;

static vfd		fds[NFDS];
static int		firstFd;
static const uint8_t	*src;
static size_t		left;
static int		client;
static int		mode;
static time_t		now;
static jmp_buf		finished;

static int	pend[64];		/* Connections not yet accepted.	*/
static struct sockaddr_in	pendAddr[64];
static int	npend;
static struct sockaddr_in	dgramAddr;
static unsigned char	dgram[512];
static int	dgramLen = -1;
static int	sendMode;
static int	failing;	/* 1: no descriptor is free, 2: fcntl fails. */

static unsigned
byte(void)
{
  if (left == 0) return 0;
  left--;
  return *src++;
}

static void
die(const char *why)
{
  fprintf(stderr, "fuzz_gdomap: %s\n", why);
  abort();
}

static int
fz_open(void)
{
  int	i;

  for (i = firstFd; i < NFDS; i++)
    {
      if (fds[i].open == 0)
	{
	  free(fds[i].big);
	  memset(&fds[i], '\0', sizeof(vfd));
	  fds[i].open = 1;
	  return i;
	}
    }
  errno = EMFILE;
  return -1;
}

static int
fz_socket(void)
{
  if (failing == 1)
    {
      failing = 0;
      errno = EMFILE;
      return -1;
    }
  return fz_open();
}

static vfd *
fz_fd(int d)
{
  if (d < 0 || d >= NFDS || fds[d].open == 0)
    {
      die("use of a closed descriptor");
    }
  return &fds[d];
}

static int
fz_close(int d)
{
  fz_fd(d)->open = 0;
  return 0;
}

static int
fz_accept(int d, void *a, socklen_t *l)
{
  int	r;

  fz_fd(d);
  if (npend == 0)
    {
      errno = EAGAIN;
      return -1;
    }
  if (failing == 1)
    {
      failing = 0;
      errno = EMFILE;
      return -1;
    }
  memcpy(a, &pendAddr[0], sizeof(struct sockaddr_in));
  r = pend[0];
  npend--;
  memmove(pend, pend + 1, npend * sizeof(int));
  memmove(pendAddr, pendAddr + 1, npend * sizeof(struct sockaddr_in));
  return r;
}

static ssize_t
fz_read(int d, void *b, size_t l)
{
  vfd		*f = fz_fd(d);
  size_t	n = f->inlen - f->inpos;

  if (n == 0)
    {
      if (f->eof)
	{
	  return 0;
	}
      errno = EAGAIN;
      return -1;
    }
  if (n > l) n = l;
  memcpy(b, (f->big ? f->big : f->in) + f->inpos, n);
  f->inpos += n;
  return n;
}

static ssize_t
fz_write(int d, const void *b, size_t l)
{
  vfd		*f;
  uint8_t	*copy;

  if (d == 1 || d == 2)
    {
      return l;
    }
  f = fz_fd(d);
  /* Read all that is sent, for AddressSanitizer. */
  copy = malloc(l + 1);
  memcpy(copy, b, l);
  free(copy);
  switch (f->wmode)
    {
      case 1:	errno = EPIPE; return -1;
      case 2:	return l > 3 ? 3 : l;
      default:	return l;
    }
}

static ssize_t
fz_recvfrom(int d, void *b, size_t l, int fl, void *a, socklen_t *al)
{
  int	n = dgramLen;

  fz_fd(d);
  if (n < 0)
    {
      errno = EAGAIN;
      return -1;
    }
  if (n > (int)l) n = l;
  memcpy(b, dgram, n);
  memcpy(a, &dgramAddr, sizeof(dgramAddr));
  dgramLen = -1;
  return n;
}


static ssize_t
fz_sendto(int d, const void *b, size_t l, int fl, void *a, socklen_t al)
{
  fz_fd(d);
  if (sendMode == 1)
    {
      sendMode = 0;
      errno = EMSGSIZE;
      return -1;
    }
  if (sendMode == 2)
    {
      sendMode = 0;
      errno = EAGAIN;
      return -1;
    }
  return l;
}

static int
fz_fcntl(int d)
{
  fz_fd(d);
  if (failing == 2)
    {
      failing = 0;
      errno = EINVAL;
      return -1;
    }
  return 0;
}

static int	bindFree;	/* Can ports be bound (server gone)?	*/

static int
fz_bind(int d, void *a, socklen_t l)
{
  fz_fd(d);
  errno = EADDRINUSE;
  return bindFree ? 0 : -1;
}

static int
fz_connect(int d, void *a, socklen_t l)
{
  vfd		*f = fz_fd(d);
  size_t	n = byte();

  n = (n == 255) ? left : n * 8;
  if (n > left) n = left;
  f->big = malloc(n + 1);
  memcpy(f->big, src, n);
  src += n;
  left -= n;
  f->inlen = n;
  f->eof = 1;
  return 0;
}

static struct sockaddr_in	infoAddr;
static struct addrinfo		infoRes;

static int
fz_getaddrinfo(const char *h, const char *s, const struct addrinfo *hints,
  struct addrinfo **res)
{
  if (h[0] == '!')
    {
      return EAI_NONAME;	/* Like the real one, leaves res alone.	*/
    }
  infoAddr.sin_family = AF_INET;
  infoAddr.sin_addr.s_addr = htonl(0x7f000001);
  infoRes.ai_family = AF_INET;
  infoRes.ai_addr = (struct sockaddr*)&infoAddr;
  *res = &infoRes;
  return 0;
}

static time_t
fz_time(time_t *t)
{
  if (t) *t = now;
  return now;
}

static const char	*files[2];

static FILE *
fz_fopen(const char *n, const char *m)
{
  const char	*s = files[n[0] == 'a' ? 0 : 1];

  return s && *s ? fmemopen((void*)s, strlen(s), "r") : 0;
}

static int	fz_select(int, fd_set*, fd_set*, fd_set*, void*);

#define	main			gdomap_main
#define	accept(D,A,L)		fz_accept(D,A,L)
#define	read(D,B,L)		fz_read(D,B,L)
#define	write(D,B,L)		fz_write(D,B,L)
#define	recvfrom(D,B,L,F,A,N)	fz_recvfrom(D,(void*)(B),L,F,A,N)
#define	sendto(D,B,L,F,A,N)	fz_sendto(D,B,L,F,A,N)
#define	bind(D,A,L)		fz_bind(D,(void*)(A),L)
#define	connect(D,A,L)		fz_connect(D,(void*)(A),L)
#define	socket(A,B,C)		fz_socket()
#define	close(D)		fz_close(D)
#define	setsockopt(A,B,C,D,E)	0
#define	fcntl(D,...)		fz_fcntl(D)
#define	select(N,R,W,E,T)	fz_select(N,R,W,E,T)
#define	getaddrinfo(H,S,I,R)	fz_getaddrinfo(H,S,I,R)
#define	freeaddrinfo(I)		((void)(I)->ai_addr)
#define	getservbyname(N,P)	((struct servent*)0)
#define	time(T)			fz_time(T)
#define	signal(S,H)		SIG_DFL
#define	perror(S)		do {} while (0)
#define	syslog(...)		do {} while (0)
#define	access(F,M)		0
#define	fopen(N,M)		fz_fopen(N,M)
#define	printf(...)		0
#define	exit(S)			longjmp(finished, 1)

#pragma GCC diagnostic ignored "-Wunused"
#include "../Tools/gdomap.c"

#undef	main
#undef	exit
#undef	printf
#undef	select
#undef	time

/* The addresses requests come from, or are about. */
static uint32_t
host(void)
{
  unsigned	b = byte();

  switch (b & 7)
    {
      case 0:	return htonl(0x7f000001);	/* local		*/
      case 1:	return htonl(0x0a000001);	/* local		*/
      case 2:	return htonl(0x0a000000 | (b << 4) | byte());
      case 3:	return htonl(0x0a000000 | (200 + (b >> 5)));
      case 4:	return htonl(0xc0a80100 | (b >> 3));
      case 5:	return 0;
      default:	return htonl(0x08080800 | b);
    }
}

/* Writes a request in 'b' (GDO_REQ_SIZE bytes). */
static void
request(unsigned char *b)
{
  static const unsigned char	types[8]
    = { 'R', 'L', 'U', 'S', 'P', 'p', 'N', 'X' };
  static const unsigned char	ptypes[8]
    = { 0x11, 0x21, 0x12, 0x22, 0, 0x11, 0x11, 0xff };
  gdo_req	r;
  unsigned	t = byte();
  unsigned	n = byte();
  unsigned	i;

  memset(&r, (t & 0x80) ? 0xff : 0, sizeof(r));
  r.rtype = types[t & 7];
  r.ptype = ptypes[(t >> 3) & 7];
  if (n == 255)
    {
      r.nsize = 255;
      memset(r.name, 'n', sizeof(r.name));
    }
  else
    {
      r.nsize = n & 15;
      for (i = 0; i < r.nsize; i++)
	{
	  r.name[i] = "abcd"[n >> 6];
	}
    }
  r.port = htonl((t & 0x40) ? byte() * 0x1003 : 1 + (n >> 4));
  if ('P' == r.rtype || 'p' == r.rtype)
    {
      uint32_t	a = host();

      memcpy(r.name, &a, 4);
      a = host();
      memcpy(r.name + 4, &a, 4);
    }
  memcpy(b, &r, sizeof(r));
}

static void
address(struct sockaddr_in *a)
{
  memset(a, '\0', sizeof(*a));
  a->sin_family = AF_INET;
  a->sin_addr.s_addr = host();
  a->sin_port = (byte() & 3) ? my_port : htons(40000);
}

static void
check(void)
{
  int		i;
  unsigned	j;
  unsigned	k;

  for (i = 1; i < map_used; i++)
    {
      if (compare(map[i-1]->name, map[i-1]->size, map[i]->name, map[i]->size)
	>= 0)
	{
	  die("names not in order");
	}
    }
  for (j = 0; j < prb_used; j++)
    {
      for (k = 0; k < j; k++)
	{
	  if (prb[j]->sin.s_addr == prb[k]->sin.s_addr)
	    {
	      die("server known twice");
	    }
	}
    }
  for (i = 0; i < FD_SETSIZE; i++)
    {
      if (FD_ISSET(i, &read_fds) || FD_ISSET(i, &write_fds))
	{
	  fz_fd(i);
	  if (getRInfo(i, 0) == 0)
	    {
	      die("no RInfo for a descriptor");
	    }
	}
    }
  for (i = firstFd; i < NFDS; i++)
    {
      if (fds[i].open && i != tcp_desc && i != udp_desc)
	{
	  int	p;

	  for (p = 0; p < npend && pend[p] != i; p++)
	    ;
	  if (p == npend && (i >= FD_SETSIZE
	    || !(FD_ISSET(i, &read_fds) || FD_ISSET(i, &write_fds))))
	    {
	      die("connection neither closed nor served");
	    }
	}
    }
}

/* What happens between two calls of select(), up to an operation 7.
 * Returns the number of seconds without anything happening, if any. */
static int
script(void)
{
  while (left > 0)
    {
      unsigned	op = byte();
      unsigned	arg = op >> 3;
      unsigned	n;
      int	d = firstFd + 2 + arg;
      vfd	*f;

      f = (d < NFDS && fds[d].open) ? &fds[d] : 0;
      switch (op & 7)
	{
	  case 0:			/* Connect.	*/
	    for (n = 0; n <= (arg >> 2) && npend < 64; n++)
	      {
		if ((d = fz_open()) < 0)
		  {
		    break;
		  }
		fds[d].wmode = arg & 3;
		pend[npend] = d;
		address(&pendAddr[npend]);
		npend++;
	      }
	    break;
	  case 1:			/* Whole request on a connection. */
	    if (f && f->inlen + GDO_REQ_SIZE <= sizeof(f->in))
	      {
		request(f->in + f->inlen);
		f->inlen += GDO_REQ_SIZE;
	      }
	    break;
	  case 2:			/* Bytes on a connection.	*/
	    for (n = byte(); f && n-- > 0 && f->inlen < sizeof(f->in);)
	      {
		f->in[f->inlen++] = byte();
	      }
	    break;
	  case 3:			/* Closed by the other end.	*/
	    if (f) f->eof = 1;
	    break;
	  case 4:			/* Datagram.	*/
	    request(dgram);
	    address(&dgramAddr);
	    dgramLen = (arg == 31) ? (int)byte() : (int)GDO_REQ_SIZE;
	    break;
	  case 5:			/* How the next calls behave.	*/
	    bindFree = arg & 1;
	    sendMode = (arg >> 1) & 3;
	    failing = arg >> 3;
	    break;
	  case 6:			/* Time passes.	*/
	    return 10 + arg * 120;
	  default:
	    return 0;
	}
      if (dgramLen >= 0)
	{
	  return 0;
	}
    }
  return 0;
}

static int
fz_select(int n, fd_set *r, fd_set *w, fd_set *e, void *t)
{
  int	i;
  int	c = 0;

  if (client)
    {
      /* Only what is sent or has been received. */
      for (i = 0; i < FD_SETSIZE; i++)
	{
	  if (r && FD_ISSET(i, r)) fz_fd(i);
	  if (w && FD_ISSET(i, w)) fz_fd(i);
	}
      return 1;
    }
  check();
  if (left == 0)
    {
      longjmp(finished, 1);
    }
  i = script();
  if (i > 0)
    {
      now += i;
      FD_ZERO(r);
      FD_ZERO(w);
      return 0;
    }
  for (i = 0; i < FD_SETSIZE; i++)
    {
      if (FD_ISSET(i, r))
	{
	  if ((i == tcp_desc && npend > 0) || (i == udp_desc && dgramLen >= 0)
	    || (i != tcp_desc && i != udp_desc
	    && (fds[i].inpos < fds[i].inlen || fds[i].eof)))
	    {
	      c++;
	    }
	  else
	    {
	      FD_CLR(i, r);
	    }
	}
      if (FD_ISSET(i, w))
	{
	  c++;
	}
    }
  return c;
}

static void
reset(void)
{
  int	i;

  while (u_queue) queue_pop();
  while (map_used > 0) map_del(map[0]);
  free(map);
  map = 0;
  map_size = 0;
  while (prb_used > 0) free(prb[--prb_used]);
  free(prb);
  prb = 0;
  prb_size = 0;
  for (i = 0; i < (int)_wInfoCount; i++) free(_wInfo[i].buf);
  free(_wInfo);
  _wInfo = 0;
  _wInfoCount = _wInfoCapacity = 0;
  free(_rInfo);
  _rInfo = 0;
  _rInfoCount = _rInfoCapacity = 0;
  while (plist)
    {
      plentry	*p = plist;

      plist = p->next;
      free(p);
    }
  free(addr); addr = 0;
  free(mask); mask = 0;
  free(bcok); bcok = 0;
  free(bcst); bcst = 0;
  interfaces = 0;
  free(local_hostname);
  local_hostname = 0;
  for (i = 0; i < NFDS; i++)
    {
      free(fds[i].big);
      fds[i].big = 0;
      fds[i].open = 0;
    }
  memset(&read_fds, '\0', sizeof(read_fds));
  memset(&write_fds, '\0', sizeof(write_fds));
  tcp_desc = udp_desc = -1;
  npend = 0;
  dgramLen = -1;
  sendMode = bindFree = failing = 0;
  last_probe = 0;
  debug = noprobe = in_config = 0;
  now = 1700000000;
}

static void
ifaces(int n)
{
  int	i;

  addr = malloc((n + 1) * IASIZE);
  mask = malloc((n + 1) * IASIZE);
  bcst = malloc((n + 1) * IASIZE);
  bcok = malloc(n + 1);
  for (i = 0; i < n; i++)
    {
      addr[i].s_addr = htonl(i ? 0x0a000000 | i : 0x7f000001);
      mask[i].s_addr = htonl(i ? 0xffff0000 : 0xff000000);
      bcst[i].s_addr = htonl(0x0a00ffff);
      bcok[i] = (n > 2) ? 0 : 1;
    }
  interfaces = n;
}

static void
runClient(void)
{
  static const char	*args[8] = { "-N", "-S", "-L", "-L",
    "-R", "-U", "-N", "-L" };
  static char	name[301];
  char		*argv[16];
  int		argc = 0;
  unsigned	b = byte();

  memset(name, 'n', sizeof(name) - 1);
  argv[argc++] = "gdomap";
  if (mode & 4) argv[argc++] = "-d";
  if ((b & 7) == 3)
    {
      argv[argc++] = "-M";
      argv[argc++] = "*";
    }
  else if ((b & 7) >= 6 || (b & 0x80))
    {
      argv[argc++] = "-M";
      argv[argc++] = (b & 8) ? "!unknown" : "host";
    }
  argv[argc++] = "-P";
  argv[argc++] = (b & 0x10) ? "70000" : "1234";
  argv[argc++] = (char*)args[b & 7];
  if (args[b & 7][1] != 'N' && args[b & 7][1] != 'S')
    {
      argv[argc++] = (b & 0x20) ? name : "server";
    }
  argv[argc] = 0;
  optind = 0;
  gdomap_main(argc, argv);
}

static char	*
text(void)
{
  size_t	n = 0;
  char		*s;

  while (n < left && src[n] != 0) n++;
  s = malloc(n + 1);
  memcpy(s, src, n);
  s[n] = '\0';
  src += n;
  left -= n;
  byte();
  return s;
}

static void
runServer(void)
{
  if (mode & 2)
    {
      char	*argv[] = { "gdomap", "-a", "a", "-c", "c", "-N",
	(mode & 16) ? "-a" : 0, "a", 0 };

      /* Any invalid file ends this here, else asking for the names does. */
      if (setjmp(finished) == 0)
	{
	  optind = 0;
	  client = 1;
	  gdomap_main((mode & 16) ? 8 : 6, argv);
	}
      client = 0;
      if (in_config || interfaces == 0)
	{
	  return;
	}
    }
  else
    {
      ifaces((mode & 16) ? 200 : 2);
    }
  if (setjmp(finished) == 0)
    {
      debug = (mode & 4) ? 3 : 0;
      noprobe = (mode & 32) ? 1 : 0;
      loopback.s_addr = htonl(0x7f000001);
      class_c_mask.s_addr = htonl(0xffffff00);
      my_port = htons(538);
      udp_desc = fz_open();
      tcp_desc = fz_open();
      getRInfo(tcp_desc, 1);
      getRInfo(udp_desc, 1);
      FD_SET(tcp_desc, &read_fds);
      FD_SET(udp_desc, &read_fds);
      init_probe();
      handle_io();
    }
}

int
LLVMFuzzerTestOneInput(const uint8_t *bytes, size_t size)
{
  src = bytes;
  left = size;
  reset();
  is_daemon = 1;		/* Log to syslog(), not the terminal.	*/
  mode = byte();
  client = mode & 1;
  firstFd = (!client && (mode & 8)) ? FD_SETSIZE - 6 : 3;
  files[0] = files[1] = 0;
  if (client)
    {
      if (setjmp(finished) == 0)
	{
	  runClient();
	}
    }
  else
    {
      char	*a = 0;
      char	*c = 0;

      if (mode & 2)
	{
	  files[0] = a = text();
	  files[1] = c = text();
	}
      runServer();
      free(a);
      free(c);
    }
  return 0;
}
