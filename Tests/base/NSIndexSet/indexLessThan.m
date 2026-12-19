/*
 * -indexLessThanIndex: and -indexLessThanOrEqualToIndex: gave NSNotFound
 * for an index beyond the last range.  Found by comparing random
 * operations with a simple model (Fuzzing/fuzz_indexset.m).
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSMutableIndexSet	*s;

  s = [NSMutableIndexSet indexSetWithIndexesInRange: NSMakeRange(2, 3)];
  [s addIndex: 10];

  PASS([s indexLessThanIndex: 11] == 10, "less than the index after the last");
  PASS([s indexLessThanIndex: 12] == 10, "less than a later index");
  PASS([s indexLessThanIndex: NSNotFound - 1] == 10,
    "less than the greatest index");
  PASS([s indexLessThanIndex: 10] == 4, "less than the last");
  PASS([s indexLessThanIndex: 4] == 3, "less than, within a range");
  PASS([s indexLessThanIndex: 2] == NSNotFound, "none less than the first");
  PASS([s indexLessThanIndex: 0] == NSNotFound, "none less than zero");

  PASS([s indexLessThanOrEqualToIndex: 10] == 10, "equal to the last");
  PASS([s indexLessThanOrEqualToIndex: 11] == 10,
    "less than or equal to the index after the last");
  PASS([s indexLessThanOrEqualToIndex: 200] == 10,
    "less than or equal to a later index");
  PASS([s indexLessThanOrEqualToIndex: 7] == 4,
    "less than or equal to an index between ranges");
  PASS([s indexLessThanOrEqualToIndex: 1] == NSNotFound,
    "none less than or equal to an index before the first");
  PASS([[NSIndexSet indexSet] indexLessThanOrEqualToIndex: 5] == NSNotFound
    && [[NSIndexSet indexSet] indexLessThanIndex: 5] == NSNotFound,
    "none in an empty set");

  [arp release];
  return 0;
}
