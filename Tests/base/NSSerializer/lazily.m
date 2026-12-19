/*
 * +deserializePropertyListLazilyFromData:atCursor:length:mutableContainers:
 * gave a proxy on which hardly any message but -self worked, which kept the
 * pointer to the cursor of the caller to use later, and did not update it.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "ObjectTesting.h"

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  NSDictionary		*plist;
  NSDictionary		*dict = nil;
  NSMutableData		*d;
  unsigned		cursor = 0;
  unsigned		end;

  plist = [NSDictionary dictionaryWithObjectsAndKeys:
    @"v", @"k", [NSArray arrayWithObjects: @"1", @"2", nil], @"a", nil];
  d = [[[NSSerializer serializePropertyList: plist] mutableCopy] autorelease];
  end = [d length];
  [d appendData: [NSSerializer serializePropertyList: @"next"]];

  PASS_RUNS(
    dict = [NSDeserializer deserializePropertyListLazilyFromData: d
							atCursor: &cursor
							  length: 0
					       mutableContainers: NO];
    [dict count], "the property list can be used")
  PASS(cursor == end, "the cursor is after the property list")
  PASS_EQUAL([dict self], plist, "it is as serialized")
  PASS([dict isKindOfClass: [NSDictionary class]], "it is a dictionary")
  PASS_EQUAL([NSDeserializer deserializePropertyListLazilyFromData: d
							  atCursor: &cursor
							    length: 0
						 mutableContainers: NO],
    @"next", "the next one can be read")

  [arp release];
  return 0;
}
