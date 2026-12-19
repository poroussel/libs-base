/* Telnet commands in the replies of an FTP server.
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
  START_SET("ftp telnet")
    const char	*only[] = { "\xff",
      "",
      "\xfd\x01" "220 hello\r\n",
      "421 bye\r\n", NULL };
    const char	*inside[] = { "220 he\xff\xfb\x01llo\r\n",
      "331 pass\xff\xf1word\r\n",
      "230 ok\r\n",
      "200 a\xff\xff" "b\r\n",
      "227 Passive (127,0,0,1,%d,%d)\r\n",
      "150 here\r\n",
      "226 done\r\n", NULL };

    PASS_EQUAL(ftpLoad(only, NULL, @"/a"), @"failed: 421 bye\r\n",
      "the first byte of a command comes alone")
    PASS_EQUAL(ftpLoad(inside, "hello", @"/a"), @"hello",
      "commands inside replies")
  END_SET("ftp telnet")
  return 0;
}
#endif
