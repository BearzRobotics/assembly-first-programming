# Chapter 19, exercise 6: a guest with no network

`-nic none` gives the guest no network device; `-nic user,restrict=on` gives it a NIC attached to QEMU's user-mode network with the restriction that the guest cannot connect to the outside. `./netcheck.sh none` lists no devices; `./netcheck.sh restricted` lists `type=nic,model=e1000e` and `type=user,...restrict=on`. QEMU was started paused (`-S`) with no disk; no guest was booted.

With no network the guest can do nothing over a network. With `restrict=on` QEMU's documentation says the guest is isolated: it cannot contact the host and nothing is routed to the outside, except explicitly set forwarding rules. That is the documented behaviour of the option, not something tested with a running guest.
