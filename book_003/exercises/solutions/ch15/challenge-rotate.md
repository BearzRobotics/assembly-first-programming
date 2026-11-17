# Challenge: log rotation

`challenge-rotate.patch` adds the command `rotate`: open the log path again (append, create) and swap it for the
current log descriptor, then close the old one. The usual sequence is `mv zsup.log zsup.log.1; zsupctl rotate`: `mv`
changes the name but the supervisor still holds the open file, so it keeps writing into `zsup.log.1` until it is told to
open the name again. `check_ch15.py` moves the log, rotates, and checks that the new file holds the `log file reopened`
line and the lines after it, and the old file holds none of them. Not done: a SIGUSR1 trigger (add it to the signalfd
mask), rotation by size, and rotation of a service's own log (the services write into pipes, not files, which is the
point of capturing output in the supervisor).
