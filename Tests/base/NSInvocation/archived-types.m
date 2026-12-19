/*
 * The method types of an archived NSInvocation were given to the runtime
 * unchecked, which calls abort() for an unknown type and reads past the end
 * of an unfinished one; and values of some types were decoded into an
 * argument frame without room for them.  Found by fuzzing
 * (Fuzzing/fuzz_types.m and fuzz_invocation.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

/* Gives the types, and fills all other values with zeros. */
@interface TypesCoder : NSCoder
{
@public
  const char	*types;
}
@end

@implementation TypesCoder
- (void) decodeValueOfObjCType: (const char*)type at: (void*)address
{
  NSUInteger	size;

  if (*type == '*')
    {
      size = strlen(types) + 1;
      *(char**)address = NSZoneMalloc(NSDefaultMallocZone(), size);
      memcpy(*(char**)address, types, size);
      return;
    }
  NSGetSizeAndAlignment(type, &size, NULL);
  memset(address, 0, size);
}
@end

static NSInvocation *
decoded(const char *types)
{
  TypesCoder	*c = [[TypesCoder new] autorelease];
  id		i = [NSInvocation alloc];

  c->types = types;
  return [[i initWithCoder: c] autorelease];
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  const char		*bad[] = {
    "", "z16@0:8", "v16@0:8z", "v@:{a", "v@:{a=i", "v@:[4", "v@:[4i", "v@:(u=",
    "v@:^", "v@:b", "v@:{a=b0I}", "v@:j", "v@:@\"NSString", "v@:]", "v@:}",
    "v@:{Opaque}", "v@:[0(u=)]", "v@:{s=(u=)}",
    "v@:[64i]",				// passed as a pointer
    "v@:{a=[2147483647[2147483647q]]}",	// size too large
    "v@:{a=b0I99999999999}" };
  unsigned		i;
  NSInvocation		*inv;
  NSMutableData		*data;
  NSRange		r;

  inv = decoded("v24@0:8{_NSRange=QQ}16");
  PASS([[inv methodSignature] numberOfArguments] == 3,
    "a valid signature is accepted")
  inv = decoded("@@:rn^{x=@[9c]}{s=b0I3b3I4}d");
  PASS([[inv methodSignature] numberOfArguments] == 5,
    "so is one without offsets, with qualifiers and bit-fields")
  for (i = 0; i < sizeof(bad) / sizeof(*bad); i++)
    {
      PASS_EXCEPTION(decoded(bad[i]), NSInvalidArgumentException,
	"types '%s' are refused", bad[i])
    }

  inv = [NSInvocation invocationWithMethodSignature:
    [NSMethodSignature signatureWithObjCTypes: "v@:i"]];
  [inv setTarget: @"target"];
  [inv setSelector: @selector(length)];
  data = [[[NSArchiver archivedDataWithRootObject: inv] mutableCopy]
    autorelease];
  PASS([[NSUnarchiver unarchiveObjectWithData: data]
    isKindOfClass: [NSInvocation class]], "an invocation can be archived")
  r = [data rangeOfData: [NSData dataWithBytes: "@0:8" length: 4]
		options: 0
		  range: NSMakeRange(0, [data length])];
  PASS(r.length == 4, "the archive has the types")
  if (r.length == 4)
    {
      ((char*)[data mutableBytes])[r.location] = 'z';
      PASS_EXCEPTION([NSUnarchiver unarchiveObjectWithData: data],
	NSInvalidArgumentException, "a changed type in an archive is refused")
    }

  [arp release];
  return 0;
}
