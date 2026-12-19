/* A data connection that cannot be opened.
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
  START_SET("ftp bad port")
    const char	*replies[] = { "220 hello\r\n",
      "230 ok\r\n",
      "200 type\r\n",
      "227 Passive (127,0,0,1,999,999)\r\n",
      "150 x\r\n", NULL };

    PASS([ftpLoad(replies, NULL, @"/a") hasPrefix: @"failed: "],
      "the load fails")
  END_SET("ftp bad port")
  return 0;
}
#endif
