/* Helpers to test the server of gdnc.
 *
 * The program is included, and its server given clients which are objects of
 * the test: no gdnc is started, and that of the user is not used.
 */
#import <Foundation/Foundation.h>

#define	main	gdnc_main
#include "gdnc.m"
#undef	main

#import "Testing.h"

@interface	TestConnection : NSObject
@end
@implementation	TestConnection
- (void) setDelegate: (id)d
{
}
- (void) setRequestTimeout: (NSTimeInterval)t
{
}
@end

static unsigned	deallocated = 0;	/* Number of clients.	*/

@interface	TestClient : NSObject
{
@public
  TestConnection	*connection;
  NSMutableArray	*received;	/* Of strings: observer:name	*/
}
@end
@implementation	TestClient
- (void) dealloc
{
  deallocated++;
  RELEASE(connection);
  RELEASE(received);
  [super dealloc];
}
- (BOOL) isProxy
{
  return YES;
}
- (void) setProtocolForProxy: (Protocol*)p
{
}
- (id) connectionForProxy
{
  return connection;
}
- (oneway void) postNotificationName: (NSString*)name
			      object: (NSString*)object
			    userInfo: (NSData*)info
			    selector: (NSString*)aSelector
				  to: (uint64_t)observer
{
  [received addObject: [NSString stringWithFormat: @"%u:%@",
    (unsigned)observer, name]];
}
/* All that was received since the last call. */
- (NSString*) text
{
  NSString	*s = [received componentsJoinedByString: @" "];

  [received removeAllObjects];
  return s;
}
@end

@interface	GDNCServer (Test)
- (id) testInit;
- (void) testConnect: (TestClient*)c;
- (NSUInteger) testNames;
- (void) test: (TestClient*)c observe: (id)name object: (id)object
  as: (uint64_t)observer behavior: (NSNotificationSuspensionBehavior)b;
- (void) testPost: (id)name object: (id)object;
@end
@implementation	GDNCServer (Test)
/* As -init, without registering with a name server. */
- (id) testInit
{
  connections = NSCreateMapTable(NSObjectMapKeyCallBacks,
    NSNonOwnedPointerMapValueCallBacks, 0);
  allObservers = NSCreateHashTable(NSNonOwnedPointerHashCallBacks, 0);
  observersForNames = [NSMutableDictionary new];
  observersForObjects = [NSMutableDictionary new];
  pending = [NSMutableArray new];
  return self;
}
- (void) testConnect: (TestClient*)c
{
  c->connection = [TestConnection new];
  c->received = [NSMutableArray new];
  [self connection: nil
    shouldMakeNewConnection: (NSConnection*)c->connection];
  [self registerClient: (id<GDNCClient>)c];
}
/* The number of names and objects the server knows. */
- (NSUInteger) testNames
{
  return [observersForNames count] + [observersForObjects count];
}
- (void) test: (TestClient*)c observe: (id)name object: (id)object
  as: (uint64_t)observer behavior: (NSNotificationSuspensionBehavior)b
{
  [self addObserver: observer
	   selector: @"received:"
	       name: name
	     object: object
 suspensionBehavior: b
		for: (id<GDNCClient>)c];
}
- (void) testPost: (id)name object: (id)object
{
  [self postNotificationName: name
		      object: object
		    userInfo: [NSData data]
	  deliverImmediately: NO
			 for: nil];
}
@end
