/* NSMutableIndexSet: operations compared with an array of flags. */
#include "fuzz_ops.h"
#define	LIMIT 300

static void
fuzz_one(NSData *data)
{
  Ops			o = { [data bytes], [data length] };
  NSMutableIndexSet	*s = [NSMutableIndexSet indexSet];
  char			m[LIMIT] = { 0 };
  int			steps = 0;

  while (o.n > 0 && steps++ < 200)
    {
      NSUInteger	op = op8(&o) % 9;
      NSUInteger	a = op8(&o);
      NSUInteger	l = op8(&o) % 40;
      NSUInteger	i, n = 0, e, f = NSNotFound, z = NSNotFound;
      NSUInteger	buf[LIMIT];

      switch (op)
	{
	  case 0: [s addIndex: a]; m[a] = 1; break;
	  case 1: [s removeIndex: a]; m[a] = 0; break;
	  case 2: [s addIndexesInRange: NSMakeRange(a, l)];
	    memset(m + a, 1, l); break;
	  case 3: [s removeIndexesInRange: NSMakeRange(a, l)];
	    memset(m + a, 0, l); break;
	  case 4:
	    { /* shift up, keeping within the model */
	      if (l == 0) break;
	      for (i = LIMIT - l; i < LIMIT; i++) if (m[i]) break;
	      if (i < LIMIT) break;
	      [s shiftIndexesStartingAtIndex: a by: l];
	      memmove(m + a + l, m + a, LIMIT - a - l); memset(m + a, 0, l);
	      break;
	    }
	  case 5:
	    {
	      if (l == 0 || l > a) break;
	      [s shiftIndexesStartingAtIndex: a by: -(NSInteger)l];
	      memmove(m + a - l, m + a, LIMIT - a); memset(m + LIMIT - l, 0, l);
	      break;
	    }
	  case 6: s = [[s mutableCopy] autorelease]; break;
	  case 7:
	    {
	      NSData	*d = [NSArchiver archivedDataWithRootObject: s];

	      CHECK([[NSUnarchiver unarchiveObjectWithData: d] isEqual: s],
		"archive");
	      break;
	    }
	  case 8:
	    {
	      NSMutableIndexSet	*t = [NSMutableIndexSet indexSetWithIndexesInRange:
		NSMakeRange(a, l)];

	      [t addIndexesInRange: NSMakeRange(0, l / 2)];
	      if (op8(&o) & 1)
		{ [s addIndexes: t]; memset(m+a, 1, l); memset(m, 1, l/2); }
	      else
		{ [s removeIndexes: t]; memset(m+a, 0, l); memset(m, 0, l/2); }
	      break;
	    }
	}
      for (i = 0; i < LIMIT; i++)
	if (m[i]) { if (n++ == 0) f = i; z = i; }
      CHECK([s count] == n, "op %d: count %d not %d", (int)op,
	(int)[s count], (int)n);
      CHECK([s firstIndex] == f && [s lastIndex] == z, "op %d: bounds", (int)op);
      for (i = 0; i < LIMIT; i++)
	CHECK([s containsIndex: i] == (m[i] != 0), "op %d: index %d", (int)op,
	  (int)i);
      n = [s getIndexes: buf maxCount: LIMIT inIndexRange: 0];
      for (i = e = 0; i < LIMIT; i++)
	if (m[i]) { CHECK(e < n && buf[e] == i, "getIndexes"); e++; }
      CHECK(e == n, "getIndexes count");
      for (e = NSNotFound, i = LIMIT; i-- > 0;)
	{
	  CHECK([s indexGreaterThanIndex: i] == e, "greater than %d", (int)i);
	  if (m[i]) e = i;
	  CHECK([s indexGreaterThanOrEqualToIndex: i] == e, "gte %d", (int)i);
	}
      for (e = NSNotFound, i = 0; i < LIMIT; i++)
	{
	  CHECK([s indexLessThanIndex: i] == e, "less than %d", (int)i);
	  if (m[i]) e = i;
	  CHECK([s indexLessThanOrEqualToIndex: i] == e, "lte %d", (int)i);
	}
      {
	NSRange	r = NSMakeRange(a, l);

	for (n = 0, i = a; i < a + l; i++) n += m[i];
	CHECK([s countOfIndexesInRange: r] == n, "countInRange");
	CHECK([s intersectsIndexesInRange: r] == (n > 0), "intersects");
	if (l > 0)
	  CHECK([s containsIndexesInRange: r] == (n == l), "containsRange");
      }
    }
}
