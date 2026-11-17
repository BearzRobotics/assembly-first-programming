# Exercise 1: the backoff of a service that always fails

`python3 ex1_backoff.py` (`backoff_ms = 30`, `backoff_max_ms = 100`, `max_restarts = 4`):

```text
delays: [30, 60, 100, 100]
bad: giving up: 4 restarts within 10000 ms
```

The delay doubles with each *consecutive* failure (30, 60), the next doubling (120) is cut to the cap (100), and the cap holds.
After the fourth restart the fifth failure finds four restarts inside the 10 s window: the service is given up on, not restarted
for ever. The window matters: a service that fails once a day never reaches the limit.
