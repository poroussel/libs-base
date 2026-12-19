/* NSMutableAttributedString: edits compared with an attribute per
 * character. */
#include "fuzz_ops.h"
#define	LIMIT 400

static void
fuzz_one(NSData *data)
{
  Ops		o = { [data bytes], [data length] };
  NSMutableAttributedString	*s;
  unsigned char	m[LIMIT];		/* value of attribute K, 0 if none */
  char		t[LIMIT + 1];
  NSUInteger	len = 0, i;
  int		steps = 0;

  s = [[[NSMutableAttributedString alloc] init] autorelease];
  while (o.n > 0 && steps++ < 100)
    {
      unsigned	op = op8(&o) % 8;
      NSRange	r = opRange(&o, len);
      unsigned	v = op8(&o) % 5;
      unsigned	add = op8(&o) % 12;
      NSDictionary *a = v == 0 ? (NSDictionary*)[NSDictionary dictionary]
	: [NSDictionary dictionaryWithObject: [NSNumber numberWithInt: v] forKey: @"K"];
      NSString	*str = [@"abcdefghijkl" substringToIndex: add];

      if (len + add > LIMIT) add = 0, str = @"";
      switch (op)
	{
	  case 0: [s setAttributes: a range: r]; memset(m + r.location, v, r.length); break;
	  case 1: [s addAttributes: a range: r]; if (v) memset(m + r.location, v, r.length); break;
	  case 2: [s removeAttribute: @"K" range: r]; memset(m + r.location, 0, r.length); break;
	  case 3: /* insert attributed */
	  case 4: /* replace with attributed */
	    {
	      NSAttributedString *x = [[[NSAttributedString alloc]
		initWithString: str attributes: a] autorelease];

	      if (op == 3) { r.length = 0; [s insertAttributedString: x atIndex: r.location]; }
	      else [s replaceCharactersInRange: r withAttributedString: x];
	      memmove(m + r.location + add, m + NSMaxRange(r), len - NSMaxRange(r));
	      memmove(t + r.location + add, t + NSMaxRange(r), len - NSMaxRange(r));
	      memset(m + r.location, v, add);
	      memcpy(t + r.location, "abcdefghijkl", add);
	      len = len - r.length + add;
	      break;
	    }
	  case 5: [s deleteCharactersInRange: r];
	    memmove(m + r.location, m + NSMaxRange(r), len - NSMaxRange(r));
	    memmove(t + r.location, t + NSMaxRange(r), len - NSMaxRange(r));
	    len -= r.length; break;
	  case 6:
	    {
	      /* Text takes the attributes of the first character replaced, or
	       * of the one before the insertion point (the first if none). */
	      unsigned char	w;

	      if (len == 0) break;
	      w = r.length > 0 ? m[r.location] : r.location > 0 ? m[r.location - 1] : m[0];
	      [s replaceCharactersInRange: r withString: str];
	      memmove(m + r.location + add, m + NSMaxRange(r), len - NSMaxRange(r));
	      memmove(t + r.location + add, t + NSMaxRange(r), len - NSMaxRange(r));
	      memset(m + r.location, w, add);
	      memcpy(t + r.location, "abcdefghijkl", add);
	      len = len - r.length + add;
	      break;
	    }
	  case 7:
	    {
	      NSAttributedString *x = [s attributedSubstringFromRange: r];

	      CHECK([x length] == r.length, "substring length");
	      for (i = 0; i < r.length; i++)
		CHECK([[x attribute: @"K" atIndex: i effectiveRange: 0] intValue] == m[r.location + i], "substring");
	      x = [NSUnarchiver unarchiveObjectWithData: [NSArchiver archivedDataWithRootObject: s]];
	      CHECK([x isEqual: s], "archive");
	      break;
	    }
	}
      CHECK([s length] == len, "op %u: length", op);
      for (i = 0; i < len; i++)
	{
	  NSRange	e, l;
	  NSUInteger	j, b = i, f = i;

	  CHECK([[s string] characterAtIndex: i] == (unsigned char)t[i], "op %u: text", op);
	  CHECK([[s attribute: @"K" atIndex: i effectiveRange: &e] intValue] == m[i], "op %u: attribute at %d of %d", op, (int)i, (int)len);
	  CHECK(NSLocationInRange(i, e) && NSMaxRange(e) <= len, "op %u: effective range", op);
	  for (j = e.location; j < NSMaxRange(e); j++) CHECK(m[j] == m[i], "op %u: range covers other", op);
	  while (b > 0 && m[b-1] == m[i]) b--;
	  while (f < len && m[f] == m[i]) f++;
	  [s attribute: @"K" atIndex: i longestEffectiveRange: &l inRange: NSMakeRange(0, len)];
	  CHECK(l.location == b && NSMaxRange(l) == f, "op %u: longest range at %d: %d,%d not %d,%d", op, (int)i, (int)l.location, (int)l.length, (int)b, (int)(f-b));
	}
    }
}
