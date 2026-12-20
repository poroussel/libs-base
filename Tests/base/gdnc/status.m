/* gdnc starts itself again in the background: the first process must report
 * success when that works. */
#import "gdnc_test.h"

#if	!defined(_WIN32)
#include <sys/wait.h>
#endif

int
main(int argc, char **argv, char **env)
{
  START_SET("status")
#if	defined(_WIN32)
  SKIP("not implemented on Windows")
#else
  int	status = -1;
  pid_t	pid;

  if (argc > 1)
    {
      /* Started by gdnc_main() in place of gdnc. */
      exit(strcmp(argv[argc - 1], "--daemon") ? 2 : 0);
    }
  fflush(stdout);
  fflush(stderr);
  pid = fork();
  if (pid == 0)
    {
      gdnc_main(argc, argv, env);
      _exit(3);
    }
  waitpid(pid, &status, 0);
  PASS(WIFEXITED(status) && WEXITSTATUS(status) == 0,
    "gdnc reports success when started in the background")
#endif
  END_SET("status")
  return 0;
}
