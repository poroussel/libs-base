/* A minimal FTP server in a thread, sending given bytes. */
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#ifndef	MSG_NOSIGNAL
#define	MSG_NOSIGNAL	0
#endif

#define	LOGIN	"220 hello\r\n", "331 password\r\n", "230 ok\r\n", \
  "200 type\r\n", "227 Passive (127,0,0,1,%d,%d)\r\n"

/* The greeting and the reply to each command, then NULL.  A reply "" stands
 * for nothing: the next one is sent a bit later, without another command.
 */
static const char	**ftpReplies;
static const char	*ftpData;		/* Sent for RETR or NLST. */
static char		ftpCommands[4096];	/* What was received.	*/
static id		ftpClient;		/* If not nil.		*/
static NSURLHandle	*ftpHandle;		/* The last one used.	*/
static int		ftpListener;
static int		ftpDataListener;

static int
ftpListen(int *port)
{
  struct sockaddr_in	a;
  socklen_t		l = sizeof(a);
  int			fd = socket(AF_INET, SOCK_STREAM, 0);

  memset(&a, '\0', sizeof(a));
  a.sin_family = AF_INET;
  a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  bind(fd, (struct sockaddr*)&a, sizeof(a));
  listen(fd, 5);
  getsockname(fd, (struct sockaddr*)&a, &l);
  *port = ntohs(a.sin_port);
  return fd;
}

static void *
ftpServe(void *arg)
{
  int	port = *(int*)arg;
  int	fd = accept(ftpListener, NULL, NULL);
  int	i;

  for (i = 0; ftpReplies[i] != NULL; i++)
    {
      char	buf[1024];
      long	n = 0;

      snprintf(buf, sizeof(buf), ftpReplies[i], port / 256, port % 256);
      send(fd, buf, strlen(buf), MSG_NOSIGNAL);
      if (ftpReplies[i + 1] != NULL && ftpReplies[i + 1][0] == '\0')
	{
	  i++;
	  usleep(100000);
	  continue;
	}
      while (n < (long)sizeof(buf) - 1 && recv(fd, buf + n, 1, 0) == 1)
	{
	  if (buf[n++] == '\n')
	    {
	      break;
	    }
	}
      buf[n] = '\0';
      if (n == 0)
	{
	  break;
	}
      strncat(ftpCommands, buf, sizeof(ftpCommands) - strlen(ftpCommands) - 1);
      if (ftpData != NULL
	&& (strncmp(buf, "RETR", 4) == 0 || strncmp(buf, "NLST", 4) == 0))
	{
	  int	dfd = accept(ftpDataListener, NULL, NULL);

	  send(dfd, ftpData, strlen(ftpData), MSG_NOSIGNAL);
	  close(dfd);
	}
    }
  close(fd);
  close(ftpListener);
  close(ftpDataListener);
  return NULL;
}

/* Loads a file from a server giving these replies.  Returns its content, or
 * "failed: " and the reason, or nil if the load does not end.
 */
static inline NSString *
ftpLoad(const char **replies, const char *data, NSString *path)
{
  static int	dataPort;
  int		port;
  NSURL		*u;
  NSURLHandle	*h;
  NSDate	*limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  pthread_t	t;

  ftpReplies = replies;
  ftpData = data;
  ftpCommands[0] = '\0';
  ftpListener = ftpListen(&port);
  ftpDataListener = ftpListen(&dataPort);
  pthread_create(&t, NULL, ftpServe, &dataPort);
  pthread_detach(t);

  u = [NSURL URLWithString: [NSString stringWithFormat:
    @"ftp://127.0.0.1:%d%@", port, path]];
  h = [[[[NSURLHandle URLHandleClassForURL: u] alloc]
    initWithURL: u cached: NO] autorelease];
  ftpHandle = h;
  if (ftpClient != nil)
    {
      [h addClient: ftpClient];
    }
  [h loadInBackground];
  while ([h status] == NSURLHandleLoadInProgress
    && [limit timeIntervalSinceNow] > 0.0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
	beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
    }
  if ([h status] == NSURLHandleLoadSucceeded)
    {
      return [[[NSString alloc] initWithData: [h availableResourceData]
	encoding: NSISOLatin1StringEncoding] autorelease];
    }
  if ([h status] == NSURLHandleLoadFailed)
    {
      return [@"failed: " stringByAppendingString: [h failureReason]];
    }
  return nil;
}
