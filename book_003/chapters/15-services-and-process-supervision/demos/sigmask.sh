#!/bin/bash
# A blocked signal mask survives execve: the program started afterwards never sees SIGTERM.
python3 -c 'import signal, os; signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGTERM}); os.execv("/bin/sleep", ["sleep", "3"])' &
pid=$!
sleep 0.3
kill -TERM $pid
sleep 0.3
kill -0 $pid 2>/dev/null && echo "still running after SIGTERM: the blocked mask survived execve"
kill -KILL $pid
wait $pid 2>/dev/null
