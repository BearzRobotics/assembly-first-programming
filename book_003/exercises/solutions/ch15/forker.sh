#!/bin/sh
# A service that starts a helper of its own (a grandchild of the supervisor) and waits for it.
sleep 31337 &
wait
