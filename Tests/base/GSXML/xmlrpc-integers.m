/*
 * GSXMLRPC encodes integers as <i4>, a signed 32 bit integer.  The
 * range check was (i & 0xffffffff) != i, which refused every negative
 * number and let through 2^31 to 2^32-1, which were then written as
 * negative numbers.  Found while writing seeds for the
 * Fuzzing/fuzz_gsxml.m harness.
 */
#import <Foundation/Foundation.h>
#import <GNUstepBase/GSXML.h>
#import "Testing.h"

/* Encodes a call with one parameter, decodes it and returns the
 * parameter.
 */
static id
roundTrip(GSXMLRPC *rpc, NSNumber *n)
{
  NSString		*call;
  NSMutableArray	*params = [NSMutableArray array];

  call = [rpc buildMethodCall: @"m"
		       params: [NSArray arrayWithObject: n]];
  if (call == nil)
    return nil;
  if ([rpc parseMethod: [call dataUsingEncoding: NSUTF8StringEncoding]
		params: params] == nil || [params count] != 1)
    return nil;
  return [params objectAtIndex: 0];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  GSXMLRPC		*rpc;

  rpc = [[[GSXMLRPC alloc] initWithURL: @"http://localhost/RPC2"]
    autorelease];
  if (rpc == nil)
    {
      /* Built without libxml2. */
      testHopeful = YES;
    }

  PASS_EQUAL(roundTrip(rpc, [NSNumber numberWithInt: 7]),
    [NSNumber numberWithInt: 7], "a positive int is encoded");
  PASS_EQUAL(roundTrip(rpc, [NSNumber numberWithInt: -1]),
    [NSNumber numberWithInt: -1], "a negative int is encoded");
  PASS_EQUAL(roundTrip(rpc, [NSNumber numberWithInt: INT32_MIN]),
    [NSNumber numberWithInt: INT32_MIN], "the smallest i4 is encoded");
  PASS_EQUAL(roundTrip(rpc, [NSNumber numberWithLongLong: INT32_MAX]),
    [NSNumber numberWithInt: INT32_MAX],
    "the largest i4, from a long long, is encoded");
  PASS_EQUAL(roundTrip(rpc, [NSNumber numberWithShort: -300]),
    [NSNumber numberWithInt: -300], "a negative short is encoded");

  PASS_EXCEPTION(roundTrip(rpc,
    [NSNumber numberWithLongLong: (long long)INT32_MAX + 1]),
    NSInternalInconsistencyException, "2^31 is refused");
  PASS_EXCEPTION(roundTrip(rpc,
    [NSNumber numberWithLongLong: (long long)INT32_MIN - 1]),
    NSInternalInconsistencyException, "-2^31-1 is refused");
  PASS_EXCEPTION(roundTrip(rpc,
    [NSNumber numberWithUnsignedInt: 3000000000U]),
    NSInternalInconsistencyException,
    "an unsigned int above 2^31 is refused, not written as negative");
  PASS_EXCEPTION(roundTrip(rpc,
    [NSNumber numberWithUnsignedLongLong: 0xffffffffffffffffULL]),
    NSInternalInconsistencyException,
    "the largest unsigned long long is refused, not written as -1");

  [arp release];
  return 0;
}
