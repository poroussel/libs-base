/* NSInvocation -initWithCoder:, as reached from NSUnarchiver and from
 * Distributed Objects.  The input is the method type string, NUL, and the
 * bytes of the values: the coder here fills each value completely, so that
 * AddressSanitizer reports a frame without room for it.
 */
#include "fuzz_common.h"

@interface FuzzCoder : NSCoder
{
@public
  const uint8_t	*p;
  size_t	n;
}
@end

@implementation FuzzCoder
- (void) decodeValueOfObjCType: (const char*)type at: (void*)address
{
  NSUInteger	size;

  if (*type == '*')
    {
      size_t	l = strnlen((const char*)p, n);
      char	*s = NSZoneCalloc(NSDefaultMallocZone(), l + 1, 1);

      memcpy(s, p, l);
      *(char**)address = s;
      p += l;
      n -= l;
      return;
    }
  NSGetSizeAndAlignment(type, &size, NULL);
  memset(address, 0, size);	/* objects and selectors are nil */
  if (strspn(type, "rnNoORVcCsSiIlLqQ") > 0 && strlen(type) == 1 && n > 0)
    {
      *(uint8_t*)address = *p++;
      n--;
    }
}
@end

static void
fuzz_one(NSData *data)
{
  FuzzCoder	*c = [[FuzzCoder new] autorelease];
  NSInvocation	*i;

  c->p = [data bytes];
  c->n = [data length];
  i = [[(id)[NSInvocation alloc] initWithCoder: c] autorelease];
  [[i methodSignature] methodReturnLength];
}
