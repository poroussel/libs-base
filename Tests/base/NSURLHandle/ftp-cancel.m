/* A load cancelled when data comes must not take what other file handles read
 * for its own data.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	defined(_WIN32)
int
main(void)
{
  return 0;
}
#else
#include "ftpServer.h"

@interface	CancelClient : NSObject
{
@public
  int	received;
}
@end

@implementation	CancelClient
- (void) URLHandle: (NSURLHandle*)h
  resourceDataDidBecomeAvailable: (NSData*)d
{
  received++;
  [h cancelLoadInBackground];
}
- (void) URLHandle: (NSURLHandle*)h
  resourceDidFailLoadingWithReason: (NSString*)r
{
}
- (void) URLHandleResourceDidBeginLoading: (NSURLHandle*)h
{
}
- (void) URLHandleResourceDidCancelLoading: (NSURLHandle*)h
{
}
- (void) URLHandleResourceDidFinishLoading: (NSURLHandle*)h
{
}
@end

int
main(void)
{
  START_SET("ftp cancel")
    const char		*replies[] = { LOGIN, "150 here\r\n", NULL };
    CancelClient	*c = [[CancelClient new] autorelease];
    NSFileHandle	*other = [NSFileHandle fileHandleWithNullDevice];

    ftpClient = c;
    ftpLoad(replies, "hello", @"/a");
    PASS(c->received == 1 && [ftpHandle status] == NSURLHandleNotLoaded,
      "the load is cancelled")
    [[NSNotificationCenter defaultCenter]
      postNotificationName: NSFileHandleReadCompletionNotification
		    object: other
		  userInfo: [NSDictionary dictionaryWithObject:
	[NSData dataWithBytes: "x" length: 1]
	forKey: NSFileHandleNotificationDataItem]];
    PASS(c->received == 1 && [ftpHandle status] == NSURLHandleNotLoaded,
      "the data of another file handle is ignored")
  END_SET("ftp cancel")
  return 0;
}
#endif
