# Exercise 4: `max_restarts = 0`

Prediction: "never restart". Result: with `restart = on-failure` and `max_restarts = 0`, a service that exits with
status 3 is started once and then the log says `giving up: 0 restarts within 10000 ms` and its state is `failed`
immediately, with `restarts=0`. The setting means "at most 0 restarts in the window", which is a correct reading but a
poor message: `restart = no` says what was meant. A configuration checker could warn about the combination.
