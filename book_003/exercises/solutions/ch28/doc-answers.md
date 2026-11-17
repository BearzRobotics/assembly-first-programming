# Documentation exercise: which clock measures an interval?

Question: `man 2 clock_gettime`. Which clocks exist, which one should a benchmark use, and what resolution do they have?

1. `CLOCK_REALTIME` is the wall-clock time. The page says it can be set (by an administrator, or by time synchronisation) and so can jump forwards or backwards: never use it to time an interval. (I did not test a jump: it needs privilege.)
2. `CLOCK_MONOTONIC` is not affected by jumps in the system time (the page says so) but *is* affected by frequency adjustments (NTP and similar slew it slightly) and does not count time the system is suspended. It does not go backwards. It is the clock for intervals, and the one `bench.zig` uses. `doc_clock.zig` reads it a million times in a row and none of the readings goes backwards.
3. `CLOCK_MONOTONIC_RAW` (Linux-specific) is "similar to `CLOCK_MONOTONIC`, but provides access to a raw hardware-based time that is not subject to frequency adjustments" (the page's words). For intervals of milliseconds the difference is far below the noise.
4. `CLOCK_PROCESS_CPUTIME_ID` counts the CPU time of the process, not the elapsed time: it does not advance while the process waits. The sampling profiler in Lab 6 counts this way (`ITIMER_PROF`).
5. `clock_getres` reports the resolution: on this machine 1 ns for the first three and for the CPU-time clock (`doc_clock.zig` prints them). A resolution of 1 ns does not mean a reading is accurate to 1 ns: two back-to-back reads of the clock differ by about ten nanoseconds (the cost of the call, see `perflab clock`).
