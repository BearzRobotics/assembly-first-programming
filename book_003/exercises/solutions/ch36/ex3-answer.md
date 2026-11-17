# Exercise 3: a handle that outlives its timer

`ex3.c` makes a set with room for one timer, adds a timer, cancels it, adds another (it takes the same slot), then cancels with the
**old** handle. The first handle is `slot 0, generation 1`; after the cancellation the slot's generation is 2, so the second timer's
handle is `slot 0, generation 2`. The old handle names generation 1, which no longer exists: `ZTIMER_ERR_STALE`, and the new timer is
**not** cancelled by the mistake (cancelling `h2` afterwards still works). Without the generation (the control library `no_generation`)
the old handle would cancel the new timer: a bug that shows up only when the slot is reused, which is why the test sequence in
`accept.py` has a case for it.

```values
h1 = slot 0, generation 1
h2 = slot 0, generation 2
cancel_h1_again = the handle is stale (the timer has fired or been cancelled)
cancel_h2 = ok
```
