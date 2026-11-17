# Exercise 2: one bug, three builds

`./variants.sh` (from the chapter directory) prints how each build mode ends. For `divzero`:

* Debug and ReleaseSafe: `signal ABRT` — Zig's own check (`panic: division by zero`) aborts the process before the CPU sees the division.
* ReleaseFast: `signal FPE` — the safety check is gone, so the CPU executes `div` by zero and raises a hardware exception, which the
  kernel turns into SIGFPE. This is the one undefined-behaviour case where the hardware still catches the bug.
For `unwrap` (using a null optional with `.?`): both safe modes abort; ReleaseFast ends normally with exit status 0 and prints a value
that was never there. Nothing catches it. That is what "undefined behaviour" means in a build without safety checks.
