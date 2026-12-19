/* A file which does not exist is not an empty directory.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#if	defined(_WIN32)
int
main(void)
{
  return 0;
}
#else
#include "ftpServer.h"

int
main(void)
{
  START_SET("ftp not found")
    const char	*missing[] = { LOGIN,
      "550 not found\r\n",
      "550 not found\r\n", NULL };
    const char	*empty[] = { LOGIN,
      "550 not a file\r\n",
      "550 x: not a plain file\r\n", NULL };

    PASS_EQUAL(ftpLoad(missing, NULL, @"/a"), @"failed: 550 not found\r\n",
      "missing file")
    PASS_EQUAL(ftpLoad(empty, NULL, @"/a"), @"", "empty directory")
  END_SET("ftp not found")
  return 0;
}
#endif
