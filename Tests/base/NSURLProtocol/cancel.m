/* A client may stop the load, and release the protocol, when it is given the
 * response or the data.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

@interface	Client : NSObject
{
@public
  NSURLProtocol	*protocol;
  int		stopAt;
  int		calls;
  BOOL		keep;
}
@end

@implementation	Client
- (void) called
{
  if (++calls == stopAt)
    {
      [protocol stopLoading];
      if (keep == NO)
	{
	  DESTROY(protocol);
	}
    }
}
- (void) URLProtocol: (NSURLProtocol*)p
  didReceiveResponse: (NSURLResponse*)r
  cacheStoragePolicy: (NSURLCacheStoragePolicy)policy
{
  [self called];
}
- (void) URLProtocol: (NSURLProtocol*)p didLoadData: (NSData*)d
{
  [self called];
}
- (void) URLProtocolDidFinishLoading: (NSURLProtocol*)p
{
  [self called];
}
- (void) URLProtocol: (NSURLProtocol*)p didFailWithError: (NSError*)e
{
  calls = -1;
}
- (int) load: (NSString*)url stopAt: (int)n
{
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];

  calls = 0;
  stopAt = n;
  protocol = [[NSURLProtocol alloc]
    initWithRequest: [NSURLRequest requestWithURL: [NSURL URLWithString: url]]
     cachedResponse: nil
	     client: (id<NSURLProtocolClient>)self];
  [protocol startLoading];
  DESTROY(protocol);
  [pool release];
  return calls;
}
@end

int
main(void)
{
  START_SET("cancel")
    NSString	*path = [NSTemporaryDirectory() stringByAppendingPathComponent:
      [[NSProcessInfo processInfo] globallyUniqueString]];
    NSString	*urls[3];
    Client	*c = [[Client new] autorelease];
    int		i;

    [@"x" writeToFile: path atomically: NO];
    urls[0] = @"data:,x";
    urls[1] = @"about:blank";
    urls[2] = [[NSURL fileURLWithPath: path] absoluteString];
    for (i = 0; i < 6; i++)
      {
	NSString	*url = urls[i % 3];
	const char	*s = [[[NSURL URLWithString: url] scheme] UTF8String];

	c->keep = (i < 3) ? YES : NO;

	PASS([c load: url stopAt: 0] == 3, "%s: three calls", s)
	PASS([c load: url stopAt: 1] == 1, "%s: stopped at the response", s)
	PASS([c load: url stopAt: 2] == 2, "%s: stopped at the data", s)
      }
    [[NSFileManager defaultManager] removeFileAtPath: path handler: nil];
  END_SET("cancel")
  return 0;
}
