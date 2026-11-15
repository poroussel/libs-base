/* GSObjCPrint(), which is called from a debugger, prints the instance
 * variables of an object, or the one whose name it is given.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include <stdio.h>
#include <unistd.h>

extern void GSObjCPrint(void *base, void *item);

@interface	Printed : NSObject
{
  int	first;
  int	second;
}
@end

@implementation	Printed
- (id) init
{
  if ((self = [super init]) != nil)
    {
      first = 1234;
      second = 5678;
    }
  return self;
}
@end

/* What GSObjCPrint() writes to the standard output. */
static NSString *
printed(id object, const char *name)
{
  NSString	*path;
  NSString	*s;
  NSFileHandle	*h;
  int		saved;

  path = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [[NSProcessInfo processInfo] globallyUniqueString]];
  [[NSFileManager defaultManager] createFileAtPath: path
					  contents: nil
					attributes: nil];
  h = [NSFileHandle fileHandleForWritingAtPath: path];
  fflush(stdout);
  saved = dup(1);
  dup2([h fileDescriptor], 1);
  GSObjCPrint((void*)object, (void*)name);
  fflush(stdout);
  dup2(saved, 1);
  close(saved);
  s = [NSString stringWithContentsOfFile: path];
  [[NSFileManager defaultManager] removeFileAtPath: path handler: nil];
  return s;
}

int main()
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];

  START_SET("GSObjCPrint")
  Printed	*p = AUTORELEASE([Printed new]);
  NSString	*s;

  s = printed(p, NULL);
  PASS([s rangeOfString: @"first = 1234"].length > 0
    && [s rangeOfString: @"second = 5678"].length > 0,
    "every variable is printed without a name")

  s = printed(p, "second");
  PASS([s rangeOfString: @"second = 5678"].length > 0,
    "the variable asked for is printed")
  PASS([s rangeOfString: @"first"].length == 0, "and no other one")

  END_SET("GSObjCPrint")

  [arp release];
  return 0;
}
