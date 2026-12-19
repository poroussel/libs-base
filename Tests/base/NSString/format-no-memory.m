/*
 * When there was no memory to convert a long string for %s, the
 * formatting code put it on the stack instead, which is even smaller.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if	defined(__linux__)
#include <sys/resource.h>
#include <unistd.h>
#endif

#if	defined(__has_feature)
#if	__has_feature(address_sanitizer)
#define	NO_LIMIT	1	/* which needs address space of its own */
#endif
#endif
#if	defined(__SANITIZE_ADDRESS__) || !defined(__linux__)
#define	NO_LIMIT	1
#endif

#define	SIZE	(64 * 1024 * 1024)

int main()
{
  START_SET("format without memory")
#if	defined(NO_LIMIT)
  SKIP("the address space can not be limited")
#else
  struct rlimit	old;
  struct rlimit	new;
  char		*s = malloc(SIZE + 1);
  unsigned long	pages = 0;
  FILE		*f = fopen("/proc/self/statm", "r");
  NSString	*name = nil;

  if (s == NULL || f == NULL || fscanf(f, "%lu", &pages) != 1)
    {
      SKIP("the address space in use is not known")
    }
  fclose(f);
  memset(s, 'x', SIZE);
  s[SIZE] = '\0';
  [NSString stringWithFormat: @"%s", "x"];	// set everything up
  getrlimit(RLIMIT_AS, &old);
  new = old;
  new.rlim_cur = (rlim_t)pages * getpagesize() + SIZE / 4;
  if (setrlimit(RLIMIT_AS, &new) != 0)
    {
      SKIP("the address space can not be limited")
    }
  NS_DURING
    {
      [NSString stringWithFormat: @"%s", s];
    }
  NS_HANDLER
    {
      name = [localException name];
    }
  NS_ENDHANDLER
  setrlimit(RLIMIT_AS, &old);
  PASS_EQUAL(name, NSMallocException,
    "a string too large to convert raises an exception")
  free(s);
#endif
  END_SET("format without memory")
  return 0;
}
