/* When TLS can not be set up, the streams must fail, neither wait for ever
 * nor be used without TLS. */
#import "stream_test.h"

int
main()
{
  START_SET("TLS set up")
#if	defined(_WIN32) || !GS_USE_GNUTLS
  SKIP("no TLS support")
#else
  int		port;
  int		l = listenOn(&port);
  Counter	*c;

  c = AUTORELEASE([Counter new]);
  [c connect: port];
  [c set: NSStreamSocketSecurityLevelNegotiatedSSL
     for: NSStreamSocketSecurityLevelKey];
  [c set: @"/nonexistent.crt" for: GSTLSCertificateFile];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&c->failed[0], 2.0);
  runUntil(&c->failed[1], 2.0);
  PASS(c->failed[0] == 1 && c->failed[1] == 1,
    "a certificate which can not be read is an error")

  c = AUTORELEASE([Counter new]);
  [c connect: port];
  [c set: NSStreamSocketSecurityLevelSSLv2
     for: NSStreamSocketSecurityLevelKey];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&c->failed[0], 2.0);
  PASS(c->failed[0] == 1, "a security level not supported is an error")
  PASS(c->opened[0] == 0 && c->opened[1] == 0, "the streams are not opened")

  c = AUTORELEASE([Counter new]);
  [c connect: port];
  [c set: NSStreamSocketSecurityLevelNone
     for: NSStreamSocketSecurityLevelKey];
  [c schedule];
  [c->ip open];
  [c->op open];
  runUntil(&c->opened[0], 2.0);
  PASS(c->opened[0] == 1, "no security is possible when it is asked for")
  close(l);
#endif
  END_SET("TLS set up")
  return 0;
}
