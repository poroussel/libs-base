/* The authorities given for a stream must be used. */
#import "stream_test.h"

int
main()
{
  START_SET("certificate authorities")
#if	defined(_WIN32) || !GS_USE_GNUTLS
  SKIP("no TLS support")
#else
  int	i;

  for (i = 0; i < 2; i++)
    {
      TLSServer	*s = AUTORELEASE([TLSServer new]);
      Counter	*c = AUTORELEASE([Counter new]);

      [c connect: [s port]];
      [c set: NSStreamSocketSecurityLevelNegotiatedSSL
	 for: NSStreamSocketSecurityLevelKey];
      [c set: @"YES" for: GSTLSVerify];
      if (i) [c set: @"../GSTLS/test.crt" for: GSTLSCAFile];
      [c schedule];
      [c->ip open];
      [c->op open];
      runUntil(i ? &c->opened[0] : &c->failed[0], 5.0);
      if (i)
	{
	  PASS(c->opened[0] == 1 && c->failed[0] == 0,
	    "a server is accepted with its authority in GSTLSCAFile")
	}
      else
	{
	  PASS(c->opened[0] == 0 && c->failed[0] == 1,
	    "a server is refused when its authority is not known")
	}
    }
#endif
  END_SET("certificate authorities")
  return 0;
}
