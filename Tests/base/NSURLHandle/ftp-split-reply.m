/* A reply of an FTP server which comes in two pieces.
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
  START_SET("ftp split reply")
    const char	*replies[] = { "22",
      "",
      "0 hello\r\n",
      "331 password\r\n",
      "230 ok\r\n",
      "200 type\r\n",
      "227 Passive (127,0,0,1,%d,%d)\r\n",
      "150 here\r\n",
      "226 done\r\n", NULL };

    PASS_EQUAL(ftpLoad(replies, "hello", @"/a"), @"hello", "split reply")
  END_SET("ftp split reply")
  return 0;
}
#endif
