/* NSDeserializer: property lists in the old NSSerializer format
 * (+deserializePropertyListFromData:...), eagerly and lazily, with
 * mutable and immutable containers.  The first byte chooses the mode;
 * the rest is the serialized data.
 */
#include "fuzz_common.h"

static void
fuzz_one(NSData *data)
{
  NSUInteger	len = [data length];
  unsigned char	mode;
  NSData	*d;
  BOOL		mutable;
  unsigned	cursor;
  id		o;

  if (len < 1)
    return;
  mode = ((const unsigned char*)[data bytes])[0];
  d = [data subdataWithRange: NSMakeRange(1, len - 1)];
  mutable = (mode & 1) ? YES : NO;
  [NSDeserializer uniquing: (mode & 2) ? YES : NO];

  if (mode & 4)
    {
      /* Lazily: the containers are decoded when used. */
      cursor = 0;
      o = [NSDeserializer deserializePropertyListLazilyFromData: d
						       atCursor: &cursor
							 length: [d length]
						mutableContainers: mutable];
    }
  else if (mode & 8)
    {
      /* Two property lists in a row, as from a stream. */
      cursor = 0;
      o = [NSDeserializer deserializePropertyListFromData: d
						atCursor: &cursor
				       mutableContainers: mutable];
      [o description];
      o = [NSDeserializer deserializePropertyListFromData: d
						atCursor: &cursor
				       mutableContainers: mutable];
    }
  else
    {
      o = [NSDeserializer deserializePropertyListFromData: d
				       mutableContainers: mutable];
    }
  /* Uses every object, which decodes the lazy ones. */
  [o description];
}
