/* Sockets with IPv6 addresses, which are larger than a struct sockaddr. */
#import <Foundation/Foundation.h>
#import <GNUstepBase/NSFileHandle+GNUstepBase.h>
#import "Testing.h"

@interface	Accepter : NSObject
{
@public
  NSFileHandle	*h;
}
@end
@implementation	Accepter
- (void) accepted: (NSNotification*)n
{
  ASSIGN(h, [[n userInfo] objectForKey:
    NSFileHandleNotificationFileHandleItem]);
}
@end

int
main()
{
  START_SET("IPv6 sockets")
  NSFileHandle	*server;
  NSFileHandle	*client;
  Accepter	*a = AUTORELEASE([Accepter new]);
  NSDate	*limit;
  NSString	*port;

  server = [NSFileHandle fileHandleAsServerAtAddress: @"::1"
					     service: @"0"
					    protocol: @"tcp"];
  if (nil == server)
    {
      SKIP("IPv6 is not available")
    }
  port = [server socketService];
  PASS([port intValue] > 0 && [[server socketAddress] isEqual: @"::1"],
    "the address of a server is right")
  PASS_EQUAL([server socketLocalAddress], @"::1", "its local one too")
  [[NSNotificationCenter defaultCenter] addObserver: a
    selector: @selector(accepted:)
    name: NSFileHandleConnectionAcceptedNotification
    object: server];
  [server acceptConnectionInBackgroundAndNotify];
  client = [NSFileHandle fileHandleAsClientInBackgroundAtAddress: @"::1"
							 service: port
							protocol: @"tcp"];
  PASS_EQUAL([client socketAddress], @"::1", "the address of a client is right")
  limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  while (nil == a->h && [limit timeIntervalSinceNow] > 0.0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
	beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
    }
  PASS(a->h != nil, "the connection is accepted")
  PASS_EQUAL([a->h socketAddress], @"::1", "the address of the peer is right")
  PASS_EQUAL([a->h socketLocalService], port, "the local port is right")
  END_SET("IPv6 sockets")
  return 0;
}
