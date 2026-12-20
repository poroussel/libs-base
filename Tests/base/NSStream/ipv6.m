/* The addresses of an IPv6 connection. */
#import "stream_test.h"

int
main()
{
  START_SET("IPv6 addresses")
#if	defined(_WIN32)
  SKIP("uses BSD sockets")
#else
  GSServerStream	*s;

  s = [GSServerStream serverStreamToAddr: @"::1" port: 0];
  [s open];
  if ([s streamStatus] != NSStreamStatusOpen)
    {
      SKIP("IPv6 is not available")
    }
  PASS_EQUAL([s propertyForKey: GSStreamLocalAddressKey], @"::1",
    "the local address is right")
  s = [GSServerStream serverStreamToAddr:
    @"fe80:1111:2222:3333:4444:5555:6666:7777" port: 1];
  PASS_EQUAL([s propertyForKey: GSStreamRemoteAddressKey],
    @"fe80:1111:2222:3333:4444:5555:6666:7777", "a long address is right")
  [s close];
#endif
  END_SET("IPv6 addresses")
  return 0;
}
