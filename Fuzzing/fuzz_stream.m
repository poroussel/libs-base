/* Fuzz the network streams (GSSocketStream) and their TLS handler (GSTLS).
 *
 * A pair of streams is connected to a peer, which is run by this program in
 * the same thread with a socket and, for TLS, GnuTLS.  The input is
 * a sequence of what the peer does (send, also what is not TLS or is altered,
 * close, reset), and of what the program using the streams does, from the
 * main loop or while being sent an event (read, write, close, release...).
 *
 * Checked: no exception, no event for a stream which was closed or
 * released, data received as it was sent, no descriptor lost, the end of the
 * connection always reported, and no TLS stream open with a peer whose
 * certificate must be refused.
 *
 * Input: mode, options, then operations.  Mode, low bits: 0 plain, 1 TLS,
 * 2 bytes of the input sent to a TLS stream, 3 TLS with a certificate made
 * from the input.  With FUZZ_TRACE in the environment, the events are printed.
 */
#include "fuzz_common.h"
#import <GNUstepBase/GSTLS.h>
#import <GNUstepBase/NSStream+GNUstepBase.h>
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <gnutls/gnutls.h>
#include <gnutls/x509.h>

#define	MODE_TLS(M)	(((M) & 3) != 0)
#define	MODE_SERVER	0x04	/* The streams are those of a server.	*/
#define	MODE_LOCAL	0x08	/* Local socket, not TCP.		*/
#define	MODE_VERIFY	0x10	/* The certificate must be verified.	*/
#define	MODE_STRANGER	0x20	/* It is not signed by the authority.	*/
#define	MODE_NAME	0x40	/* The name of the peer is checked.	*/
#define	MODE_LATE	0x80	/* Scheduled after being opened.	*/

#define	OPT_PLAINREAD	0x01	/* Events without operation are ignored.*/
#define	OPT_REFUSED	0x02	/* Nothing listens (client).		*/
#define	OPT_ONE		0x04	/* Only one delegate.			*/
#define	OPT_TLS12	0x08	/* Peer limited to TLS 1.2.		*/

static const char	*keyText =
  "-----BEGIN PRIVATE KEY-----\n"
  "MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgmqbsMiKATk0EtZYH\n"
  "neIhFdL6NeaLeDfyMNotwMd5VYuhRANCAATTEL63MfMYGYUyjv3i0lisczeSzxv+\n"
  "LGibPNKuBnZdcWOxMCf2WXRrkzuRRIS2uklvTd8TMNr8N2laemhpGqEq\n"
  "-----END PRIVATE KEY-----\n";

/* The authority, with the same key as the peer. */
static const char	*caText =
  "-----BEGIN CERTIFICATE-----\n"
  "MIIBmjCCAT+gAwIBAgIULr9hQcA6jyciljJdTU46BP/S+6kwCgYIKoZIzj0EAwIw\n"
  "ITENMAsGA1UECgwEZnV6ejEQMA4GA1UEAwwHZnV6eiBDQTAgFw0yNjEyMjAxMDAx\n"
  "MjlaGA8yMTI2MTEyNjEwMDEyOVowITENMAsGA1UECgwEZnV6ejEQMA4GA1UEAwwH\n"
  "ZnV6eiBDQTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABNMQvrcx8xgZhTKO/eLS\n"
  "WKxzN5LPG/4saJs80q4Gdl1xY7EwJ/ZZdGuTO5FEhLa6SW9N3xMw2vw3aVp6aGka\n"
  "oSqjUzBRMB0GA1UdDgQWBBREv3TL+0mrgVCisfP5hqrmEClPQjAfBgNVHSMEGDAW\n"
  "gBREv3TL+0mrgVCisfP5hqrmEClPQjAPBgNVHRMBAf8EBTADAQH/MAoGCCqGSM49\n"
  "BAMCA0kAMEYCIQD+zEL2BdOuU6wzMb1KdYD3PF8M34HEY4VE4YxyWYYmqQIhAKun\n"
  "DBJxd89H2Vz7q4oVKsXyUS8MNwT40YlJFXZbPXPs\n"
  "-----END CERTIFICATE-----\n";

static const uint8_t		*in;
static size_t			left;
static uint8_t			mode;
static uint8_t			options;
static const char		*step = "";

static gnutls_x509_privkey_t	key;
static gnutls_x509_crt_t	ca;
static gnutls_certificate_credentials_t	stdCred;
static char			sockPath[100];
static char			filePath[80];

static void
die(const char *why)
{
  fprintf(stderr, "fuzz_stream: %s (%s, mode %02x options %02x)\n",
    why, step, mode, options);
  abort();
}

static uint8_t
next(void)
{
  if (0 == left) return 0;
  left--;
  return *in++;
}

/* Byte n of what is sent in a direction. */
static inline uint8_t
pattern(uint32_t n)
{
  return (uint8_t)(n * 31 + (n >> 8) * 7 + 1);
}

static void
quiet(NSString *message)
{
}

/* The peer.
 */
static int			peer = -1;
static gnutls_session_t		session;
static gnutls_certificate_credentials_t	peerCred;
static BOOL			peerReady;	/* Handshake done.	*/
static BOOL			peerEnded;
static BOOL			altered;	/* What it sends.	*/
static uint32_t			peerSent;
static uint32_t			peerGot;
static int			alterAt;

static ssize_t
peerPush(gnutls_transport_ptr_t p, const void *buf, size_t len)
{
  uint8_t	copy[20000];
  ssize_t	n;

  if (len > sizeof(copy)) len = sizeof(copy);
  memcpy(copy, buf, len);
  if (alterAt >= 0)
    {
      if ((size_t)alterAt < len)
	{
	  copy[alterAt] ^= 0x41;
	  altered = YES;
	  alterAt = -1;
	}
      else
	{
	  alterAt -= len;
	}
    }
  n = send(peer, copy, len, MSG_NOSIGNAL | MSG_DONTWAIT);
  if (n < 0) gnutls_transport_set_errno(session, errno);
  return n;
}

static ssize_t
peerPull(gnutls_transport_ptr_t p, void *buf, size_t len)
{
  ssize_t	n = recv(peer, buf, len, MSG_DONTWAIT);

  if (n < 0) gnutls_transport_set_errno(session, errno);
  return n;
}

static void
check(int ret, const char *what)
{
  if (ret < 0)
    {
      fprintf(stderr, "%s: %s\n", what, gnutls_strerror(ret));
      abort();
    }
}

static gnutls_certificate_credentials_t
makeCred(BOOL stranger, BOOL fromInput)
{
  gnutls_certificate_credentials_t	c;
  gnutls_x509_crt_t	crt;
  gnutls_x509_crt_t	issuer = ca;
  const char		*name = "good.example";
  int			i;

  check(gnutls_x509_crt_init(&crt), "crt_init");
  gnutls_x509_crt_set_version(crt, 3);
  gnutls_x509_crt_set_key(crt, key);
  gnutls_x509_crt_set_serial(crt, "\1\2\3", 3);
  gnutls_x509_crt_set_activation_time(crt, 1700000000);
  gnutls_x509_crt_set_expiration_time(crt, 4000000000);
  gnutls_x509_crt_set_dn_by_oid(crt, GNUTLS_OID_X520_COMMON_NAME, 0,
    name, strlen(name));
  if (fromInput)
    {
      /* Parts given by the input: count, then kind, length and bytes. */
      int	count = next() & 7;

      for (i = 0; i < count; i++)
	{
	  uint8_t	kind = next();
	  size_t	len = next();
	  uint8_t	b[256];

	  if (len > left) len = left;
	  memcpy(b, in, len);
	  b[len] = 0;
	  in += len;
	  left -= len;
	  switch (kind % 8)
	    {
	      case 0:
		gnutls_x509_crt_set_dn_by_oid(crt,
		  GNUTLS_OID_X520_ORGANIZATION_NAME, 0, b, len);
		break;
	      case 1:
		gnutls_x509_crt_set_dn_by_oid(crt,
		  GNUTLS_OID_X520_COMMON_NAME, 0, b, len);
		break;
	      case 2:
		gnutls_x509_crt_set_dn_by_oid(crt, "1.2.3.4", 1, b, len);
		break;
	      case 3:
		gnutls_x509_crt_set_subject_alt_name(crt, GNUTLS_SAN_DNSNAME,
		  b, len, GNUTLS_FSAN_APPEND);
		break;
	      case 4:
		gnutls_x509_crt_set_subject_alt_name(crt, GNUTLS_SAN_URI,
		  b, len, GNUTLS_FSAN_APPEND);
		break;
	      case 5:
		gnutls_x509_crt_set_extension_by_oid(crt, "1.2.3.5",
		  b, len, 0);
		break;
	      case 6:
		if (len) gnutls_x509_crt_set_serial(crt, b, len);
		break;
	      case 7:
		gnutls_x509_crt_set_extension_by_oid(crt, "2.5.29.31",
		  b, len, 0);
		break;
	    }
	}
    }
  if (stranger) issuer = crt;	/* Self signed. */
  if (gnutls_x509_crt_sign2(crt, issuer, key, GNUTLS_DIG_SHA256, 0) < 0)
    {
      gnutls_x509_crt_deinit(crt);	/* Parts which are refused. */
      return stdCred;
    }
  check(gnutls_certificate_allocate_credentials(&c), "cred");
  check(gnutls_certificate_set_x509_key(c, &crt, 1, key), "set_key");
  gnutls_x509_crt_deinit(crt);
  return c;
}

static void
peerSetup(void)
{
  struct linger	l = { 1, 0 };
  int		size = 4096;

  fcntl(peer, F_SETFL, fcntl(peer, F_GETFL) | O_NONBLOCK);
  if (NO == (mode & MODE_LOCAL))
    {
      /* No TIME_WAIT. */
      setsockopt(peer, SOL_SOCKET, SO_LINGER, &l, sizeof(l));
    }
  setsockopt(peer, SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
  if ((mode & 3) == 1 || (mode & 3) == 3)
    {
      check(gnutls_init(&session, (mode & MODE_SERVER)
	? GNUTLS_CLIENT : GNUTLS_SERVER), "init");
      gnutls_priority_set_direct(session, (options & OPT_TLS12)
	? "NORMAL:-VERS-ALL:+VERS-TLS1.2" : "NORMAL", NULL);
      gnutls_credentials_set(session, GNUTLS_CRD_CERTIFICATE, peerCred);
      gnutls_transport_set_push_function(session, peerPush);
      gnutls_transport_set_pull_function(session, peerPull);
      gnutls_transport_set_ptr(session, NULL);
    }
}

static void
peerRead(int max)
{
  uint8_t	buf[4096];
  ssize_t	n;
  ssize_t	i;

  if (peer < 0) return;
  while (max-- > 0)
    {
      if (session)
	{
	  if (NO == peerReady) return;
	  n = gnutls_record_recv(session, buf, sizeof(buf));
	}
      else
	{
	  n = recv(peer, buf, sizeof(buf), MSG_DONTWAIT);
	}
      if (n <= 0) return;
      if (2 == (mode & 3)) continue;
      for (i = 0; i < n; i++)
	{
	  if (buf[i] != pattern(peerGot++))
	    {
	      die("what the peer received is not what was written");
	    }
	}
    }
}

static void
peerShake(void)
{
  if (session && peer >= 0 && NO == peerReady && NO == peerEnded)
    {
      int	ret = gnutls_handshake(session);

      if (0 == ret) peerReady = YES;
      else if (gnutls_error_is_fatal(ret)) peerEnded = YES;
    }
}

static void
peerWrite(size_t len)
{
  uint8_t	buf[8192];
  ssize_t	n;
  size_t	i;

  if (peer < 0) return;
  if (len > sizeof(buf)) len = sizeof(buf);
  for (i = 0; i < len; i++) buf[i] = pattern(peerSent + i);
  if (session)
    {
      if (NO == peerReady) return;
      do
	{
	  n = gnutls_record_send(session, buf, len);
	  if (GNUTLS_E_AGAIN == n) peerRead(1);
	}
      while (GNUTLS_E_INTERRUPTED == n);
      if (n < 0 && NO == gnutls_error_is_fatal(n))
	{
	  /* GnuTLS wants the same call again: give up sending. */
	  peerEnded = YES;
	  peerReady = NO;
	}
    }
  else
    {
      n = send(peer, buf, len, MSG_NOSIGNAL | MSG_DONTWAIT);
    }
  if (n > 0) peerSent += n;
}

/* Sends bytes of the input, which are not those expected. */
static void
peerRaw(size_t len)
{
  if (len > left) len = left;
  if (peer >= 0 && len > 0)
    {
      (void)send(peer, in, len, MSG_NOSIGNAL | MSG_DONTWAIT);
      altered = YES;
    }
  in += len;
  left -= len;
}

static void
peerClose(BOOL reset)
{
  if (peer < 0) return;
  if (NO == reset)
    {
      if (session && peerReady) gnutls_bye(session, GNUTLS_SHUT_WR);
      shutdown(peer, SHUT_WR);
      peerRead(100);
    }
  close(peer);
  peer = -1;
}

/* The user of the streams.
 */
@interface	User : NSObject
{
@public
  NSInputStream		*i;
  NSOutputStream	*o;
  NSStream		*closedI;	/* Not retained. */
  NSStream		*closedO;
  uint32_t		got;
  uint32_t		written;
  unsigned		events;
  unsigned		depth;
  id			errorI;		/* When closed, not retained. */
  id			errorO;
  BOOL			loose;		/* One released, not closed. */
  BOOL			ended;		/* Input: end or error.	*/
  BOOL			opened;
  BOOL			scheduledI;
  BOOL			scheduledO;
}
- (void) act: (uint8_t)op;
- (void) read: (NSUInteger)len;
- (void) schedule: (BOOL)flag input: (BOOL)isInput;
- (void) write: (NSUInteger)len;
@end

@implementation	User
- (void) schedule: (BOOL)flag input: (BOOL)isInput
{
  NSStream	*s = isInput ? (NSStream*)i : (NSStream*)o;
  NSRunLoop	*loop = [NSRunLoop currentRunLoop];

  if (flag)
    {
      [s scheduleInRunLoop: loop forMode: NSDefaultRunLoopMode];
    }
  else
    {
      [s removeFromRunLoop: loop forMode: NSDefaultRunLoopMode];
    }
  if (isInput) scheduledI = flag; else scheduledO = flag;
}

- (void) read: (NSUInteger)len
{
  uint8_t	*buf;
  NSInteger	n;
  NSInteger	c;

  if (nil == i) return;
  buf = malloc(len);
  n = [i read: buf maxLength: len];
  if (getenv("FUZZ_TRACE"))
    {
      fprintf(stderr, "read %d of %d: status %d\n", (int)n, (int)len,
	(int)[i streamStatus]);
    }
  if (n > (NSInteger)len) die("read more than asked");
  if (n > 0 && (mode & 3) != 2)
    {
      for (c = 0; c < n; c++)
	{
	  if (buf[c] != pattern(got++) && (MODE_TLS(mode) || NO == altered))
	    {
	      die("what was read is not what the peer sent");
	    }
	}
      if (MODE_TLS(mode) && got > peerSent) die("read more than was sent");
    }
  if (2 == (mode & 3) && n > 0) die("data read without TLS");
  free(buf);
}

- (void) write: (NSUInteger)len
{
  uint8_t	*buf;
  NSInteger	n;
  NSUInteger	c;

  if (nil == o) return;
  buf = malloc(len);
  for (c = 0; c < len; c++) buf[c] = pattern(written + c);
  n = [o write: buf maxLength: len];
  if (n > (NSInteger)len) die("wrote more than asked");
  if (n > 0) written += n;
  free(buf);
}

- (void) closeInput
{
  [i close];
  if (closedI != i) errorI = [i streamError];
  closedI = i;
  scheduledI = NO;
}

- (void) closeOutput
{
  [o close];
  if (closedO != o) errorO = [o streamError];
  closedO = o;
  scheduledO = NO;
}

- (void) act: (uint8_t)op
{
  static NSString	*names[] = {
    @"GSStreamLocalAddressKey", @"GSStreamLocalPortKey",
    @"GSStreamRemoteAddressKey", @"GSStreamRemotePortKey" };
  NSStream		*s;
  uint8_t		*b;
  NSUInteger		l;

  switch (op & 0x0f)
    {
      case 0: step = "read"; [self read: 1 + next()]; break;
      case 1: step = "write"; [self write: 1 + next()]; break;
      case 2: step = "big read"; [self read: 20000]; break;
      case 3: step = "big write"; [self write: 256 * (1 + next())]; break;
      case 4:
	step = "close input";
	[self closeInput];
	break;
      case 5:
	step = "close output";
	[self closeOutput];
	break;
      case 6:
	/* As in Apple's documentation. */
	step = "close, remove and release input";
	[self closeInput];
	[self schedule: NO input: YES];
	s = i;
	i = nil;
	RELEASE(s);
	break;
      case 7:
	step = "close, remove and release output";
	[self closeOutput];
	[self schedule: NO input: NO];
	s = o;
	o = nil;
	RELEASE(s);
	break;
      case 8:
	step = "release input";
	s = i;
	loose = YES;
	i = nil;
	RELEASE(s);
	break;
      case 9:
	step = "release output";
	s = o;
	loose = YES;
	o = nil;
	RELEASE(s);
	break;
      case 10:
	step = "unschedule";
	[self schedule: NO input: (op & 0x10) ? YES : NO];
	break;
      case 11:
	step = "schedule";
	[self schedule: YES input: (op & 0x10) ? YES : NO];
	break;
      case 12:
	step = "query";
	s = (op & 0x10) ? (NSStream*)i : (NSStream*)o;
	[s propertyForKey: names[(op >> 5) & 3]];
	[s description];
	[s streamError];
	[i hasBytesAvailable];
	[o hasSpaceAvailable];
	[i getBuffer: &b length: &l];
	break;
      case 13:
	step = "both closed and released";
	[self closeInput];
	[self closeOutput];
	DESTROY(i);
	DESTROY(o);
	break;
      case 14:
	step = "open again";
	[((op & 0x10) ? (NSStream*)i : (NSStream*)o) open];
	break;
      case 15:
	if (depth < 2)
	  {
	    step = "nested loop";
	    depth++;
	    [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
				     beforeDate: [NSDate distantPast]];
	    depth--;
	  }
	break;
    }
}

- (void) stream: (NSStream*)s handleEvent: (NSStreamEvent)e
{
  uint8_t	op;

  if (getenv("FUZZ_TRACE"))
    {
      fprintf(stderr, "%s event %d status %d left %d\n", s == i ? "in" : "out",
	(int)e, (int)[s streamStatus], (int)left);
    }
  if (++events > 4000) die("endless events");
  /* A stream which is only released may be kept for a while. */
  if (s != i && s != o && loose) return;
  if (s != i && s != o) die("event from a stream which was released");
  if (s == closedI || s == closedO) die("event from a closed stream");
  if (NSStreamEventOpenCompleted == e)
    {
      opened = YES;
      if (2 == (mode & 3)) die("open without TLS");
      if ((mode & MODE_VERIFY) && (mode & MODE_STRANGER)
	&& MODE_TLS(mode) && NO == (mode & MODE_SERVER))
	{
	  die("open with a certificate which is not trusted");
	}
    }
  if (s == i && (NSStreamEventEndEncountered == e
    || NSStreamEventErrorOccurred == e))
    {
      ended = YES;
    }
  op = next();
  if (op & 0x80)
    {
      [self act: op];
    }
  else if (NSStreamEventHasBytesAvailable == e
    && NO == (options & OPT_PLAINREAD))
    {
      step = "event read";
      [self read: 4096];
    }
}
@end

static int
descriptors(void)
{
  DIR		*d = opendir("/proc/self/fd");
  struct dirent	*e;
  int		n = 0;

  while ((e = readdir(d)) != 0) n++;
  closedir(d);
  return n;
}

static void
pass(void)
{
  ENTER_POOL
  [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
			   beforeDate: [NSDate distantPast]];
  LEAVE_POOL
}

static void
setOptions(NSStream *s)
{
  if (MODE_TLS(mode))
    {
      [s setProperty: NSStreamSocketSecurityLevelNegotiatedSSL
	      forKey: NSStreamSocketSecurityLevelKey];
      [s setProperty: (mode & MODE_VERIFY) ? @"YES" : @"NO"
	      forKey: GSTLSVerify];
      if (mode & MODE_SERVER)
	{
	  [s setProperty: [NSString stringWithFormat: @"%s.crt", filePath]
		  forKey: GSTLSCertificateFile];
	  [s setProperty: [NSString stringWithFormat: @"%s.key", filePath]
		  forKey: GSTLSCertificateKeyFile];
	}
      else if (mode & MODE_NAME)
	{
	  [s setProperty: @"good.example" forKey: GSTLSServerName];
	}
    }
}

/* A loopback address of this process: a port which was just closed may be
 * given to another harness running at the same time, and connecting to it must
 * still fail.
 */
static in_addr_t
address(void)
{
  return htonl(0x7f000000 | (((unsigned)getpid() & 0x3fffff) << 1) | 0x800000);
}

static int
listener(struct sockaddr *a, socklen_t *len)
{
  int	fd = socket(a->sa_family, SOCK_STREAM, 0);

  if (fd < 0 || bind(fd, a, *len) < 0 || listen(fd, 1) < 0
    || getsockname(fd, a, len) < 0)
    {
      perror("fuzz_stream: listener");
      exit(1);
    }
  return fd;
}

/* Makes the streams and connects them to the peer. */
static BOOL
start(User *u)
{
  union {
    struct sockaddr	s;
    struct sockaddr_in	in;
    struct sockaddr_un	un;
  }			a;
  socklen_t		len;
  NSString		*path = [NSString stringWithUTF8String: sockPath];
  struct in_addr	own = { address() };
  NSString		*host = [NSString stringWithUTF8String: inet_ntoa(own)];
  BOOL			local = (mode & MODE_LOCAL) ? YES : NO;

  memset(&a, 0, sizeof(a));
  if (local)
    {
      unlink(sockPath);
      a.un.sun_family = AF_LOCAL;
      strcpy(a.un.sun_path, sockPath);
      len = sizeof(a.un);
    }
  else
    {
      a.in.sin_family = AF_INET;
      a.in.sin_addr.s_addr = address();
      len = sizeof(a.in);
    }
  if (mode & MODE_SERVER)
    {
      GSServerStream	*server;

      server = local ? [GSServerStream serverStreamToAddr: path]
	: [GSServerStream serverStreamToAddr: host port: 0];
      setOptions(server);
      [server open];
      if (NSStreamStatusOpen != [server streamStatus]) die("no server");
      if (NO == local)
	{
	  a.in.sin_port = htons([[server propertyForKey:
	    GSStreamLocalPortKey] intValue]);
	}
      peer = socket(a.s.sa_family, SOCK_STREAM, 0);
      if (connect(peer, &a.s, len) < 0) die("cannot connect");
      [server acceptWithInputStream: &u->i outputStream: &u->o];
      [server close];
      if (nil == u->i || nil == u->o) die("not accepted");
      RETAIN(u->i);
      RETAIN(u->o);
    }
  else
    {
      int	l = listener(&a.s, &len);

      if (options & OPT_REFUSED)
	{
	  close(l);
	  l = -1;
	}
      if (local)
	{
	  [NSStream getLocalStreamsToPath: path
			      inputStream: &u->i
			     outputStream: &u->o];
	}
      else
	{
	  [NSStream getStreamsToHost: [NSHost hostWithAddress: host]
				port: ntohs(a.in.sin_port)
			 inputStream: &u->i
			outputStream: &u->o];
	}
      RETAIN(u->i);
      RETAIN(u->o);
      setOptions(u->i);
      setOptions(u->o);
      [u->i setDelegate: u];
      if (NO == (options & OPT_ONE)) [u->o setDelegate: u];
      if (NO == (mode & MODE_LATE))
	{
	  [u schedule: YES input: YES];
	  [u schedule: YES input: NO];
	}
      else if (NO == local)
	{
	  /* It would wait to be connected, without events. */
	  [u schedule: YES input: YES];
	}
      step = "open input";
      [u->i open];
      step = "open output";
      [u->o open];
      if (l >= 0)
	{
	  peer = accept(l, 0, 0);
	  close(l);
	}
      [u schedule: YES input: YES];
      [u schedule: YES input: NO];
    }
  if (local) unlink(sockPath);
  if (peer >= 0) peerSetup();
  if (mode & MODE_SERVER)
    {
      [u->i setDelegate: u];
      if (NO == (options & OPT_ONE)) [u->o setDelegate: u];
      [u schedule: YES input: YES];
      [u schedule: YES input: NO];
      step = "open input";
      [u->i open];
      step = "open output";
      [u->o open];
    }
  return YES;
}

static void
run(void)
{
  ENTER_POOL
  User		*u = [User new];
  int		n;

  if (3 == (mode & 3)) peerCred = makeCred((mode & MODE_STRANGER), YES);
  else if (1 == (mode & 3))
    {
      peerCred = (mode & MODE_STRANGER) ? makeCred(YES, NO) : stdCred;
    }
  {
    /* The streams must only be kept by the user. */
    ENTER_POOL
    start(u);
    LEAVE_POOL
  }
  /* Most inputs should get past the handshake. */
  if (session && (options & 0x80) == 0)
    {
      for (n = 0; n < 8 && NO == peerReady && NO == peerEnded; n++)
	{
	  step = "handshake";
	  peerShake();
	  pass();
	}
    }
  while (left > 0)
    {
      uint8_t	op = next();

      switch (op & 0x0f)
	{
	  case 0: case 1: step = "loop"; pass(); break;
	  case 2: step = "peer"; peerWrite(1 + next()); pass(); break;
	  case 3: step = "peer"; peerWrite(32 * next()); break;
	  case 4: step = "peer"; peerRead(1 + (op >> 4)); break;
	  case 5: step = "peer"; peerShake(); pass(); break;
	  case 6: step = "peer"; peerRaw(next()); pass(); break;
	  case 7: step = "peer"; alterAt = next(); break;
	  case 8:
	    step = "peer";
	    if (op & 0x80) { peerClose(op & 0x40); pass(); }
	    break;
	  case 9:
	    if ((op & 0x80) && peer >= 0)
	      {
		step = "peer half closed";
		shutdown(peer, SHUT_WR);
		pass();
	      }
	    break;
	  case 10:
	    if (session && peerReady && (op & 0x80))
	      {
		step = "new keys";
		gnutls_session_key_update(session, GNUTLS_KU_PEER);
	      }
	    break;
	  default: [u act: next()]; break;
	}
    }

  /* The connection is closed by the peer: that must be reported. */
  step = "last";
  peerClose(NO);
  for (n = 0; n < 20 && NO == u->ended; n++)
    {
      pass();
      if (u->i != nil && u->closedI != u->i && u->scheduledI && n > 3
	&& NO == u->ended) [u read: 20000];
    }
  if (u->i != nil && u->closedI != u->i && u->scheduledI && NO == u->ended)
    {
      fprintf(stderr, "status %d\n", (int)[u->i streamStatus]);
      die("the end of the connection is not reported");
    }
  step = "end";
  if ((u->i != nil && u->closedI == u->i && u->errorI != [u->i streamError])
    || (u->o != nil && u->closedO == u->o && u->errorO != [u->o streamError]))
    {
      die("error of a stream which was already closed");
    }
  if (u->closedI != u->i) [u closeInput];
  if (u->closedO != u->o) [u closeOutput];
  [u->i setDelegate: nil];
  [u->o setDelegate: nil];
  RELEASE(u->i);
  RELEASE(u->o);
  u->i = nil;
  u->o = nil;
  pass();
  RELEASE(u);
  LEAVE_POOL
  if (session) gnutls_deinit(session);
  if (peerCred && peerCred != stdCred)
    {
      gnutls_certificate_free_credentials(peerCred);
    }
  session = 0;
  peerCred = 0;
}

static void
writeFile(const char *suffix, const char *text)
{
  NSString	*name = [NSString stringWithFormat: @"%s%s", filePath, suffix];

  [[NSString stringWithUTF8String: text] writeToFile: name atomically: YES
    encoding: NSASCIIStringEncoding error: NULL];
}

static void
setup(void)
{
  gnutls_datum_t	d;
  const char		*dir = getenv("TMPDIR") ? getenv("TMPDIR") : "/tmp";

  signal(SIGPIPE, SIG_IGN);
  if (getenv("FUZZ_TRACE"))
    {
      [[[NSProcessInfo processInfo] debugSet] addObject: @"NSStream"];
      [[NSProcessInfo processInfo] setDebugLoggingEnabled: YES];
    }
  else
    {
      _NSLog_printf_handler = quiet;
    }
  snprintf(filePath, sizeof(filePath), "%s/fuzz_stream.%u", dir,
    (unsigned)getuid());
  snprintf(sockPath, sizeof(sockPath), "%s.%u", filePath,
    (unsigned)getpid());
  writeFile(".crt", caText);
  writeFile(".key", keyText);
  setenv("GS_TLS_CA_FILE",
    [[NSString stringWithFormat: @"%s.crt", filePath] UTF8String], 1);
  setenv("GS_TLS_CA_OVERRIDE", "YES", 1);
  gnutls_global_init();
  d.data = (unsigned char*)keyText;
  d.size = strlen(keyText);
  gnutls_x509_privkey_init(&key);
  check(gnutls_x509_privkey_import(key, &d, GNUTLS_X509_FMT_PEM), "key");
  d.data = (unsigned char*)caText;
  d.size = strlen(caText);
  gnutls_x509_crt_init(&ca);
  check(gnutls_x509_crt_import(ca, &d, GNUTLS_X509_FMT_PEM), "ca");
  stdCred = makeCred(NO, NO);
  /* What is made on first use. */
  mode = 1;
  run();
  mode = 1 | MODE_SERVER;
  run();
  if (peer >= 0) close(peer);
}

static void
fuzz_one(NSData *data)
{
  static BOOL	beenHere = NO;
  int		before;

  if (NO == beenHere)
    {
      beenHere = YES;
      setup();
    }
  in = [data bytes];
  left = [data length];
  if (left < 3) return;
  mode = next();
  options = next();
  peer = -1;
  peerReady = peerEnded = altered = NO;
  peerSent = peerGot = 0;
  alterAt = -1;
  before = descriptors();
  NS_DURING
    {
      run();
    }
  NS_HANDLER
    {
      fprintf(stderr, "%s: %s\n", [[localException name] UTF8String],
	[[localException reason] UTF8String]);
      die("exception");
    }
  NS_ENDHANDLER
  if (peer >= 0) close(peer);
  if (descriptors() != before) die("descriptor not closed");
}
