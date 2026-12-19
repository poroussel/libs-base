/* A URL must not give commands to an FTP server.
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
  START_SET("ftp newline")
    const char	*replies[] = { LOGIN,
      "150 here\r\n",
      "226 done\r\n", NULL };
    NSString	*s;

    s = ftpLoad(replies, NULL, @"/a%0D%0ADELE%20b");
    PASS([s hasPrefix: @"failed: "], "a path with a newline is refused")
    PASS(strstr(ftpCommands, "DELE") == NULL, "nothing is sent")
    PASS_EQUAL(ftpLoad(replies, "hello", @"/a%20b"), @"hello",
      "other escapes are accepted")
    PASS(strstr(ftpCommands, "RETR /a b\r\n") != NULL, "and decoded")
  END_SET("ftp newline")
  return 0;
}
#endif
