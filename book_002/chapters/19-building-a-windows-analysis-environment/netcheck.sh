#!/bin/sh
# netcheck.sh restricted|none - start QEMU PAUSED (-S), with no disk and no display, with the network option of an analysis guest,
# ask its monitor what network it has, and quit. This proves that the option is accepted and what it creates. It does not boot a guest.
case "$1" in
  restricted) NIC="-nic user,restrict=on" ;;
  none)       NIC="-nic none" ;;
  *) echo "usage: netcheck.sh restricted|none" >&2; exit 2 ;;
esac
printf 'info network\nquit\n' | timeout 20 qemu-system-x86_64 -machine q35 -m 256 $NIC -display none -S -monitor stdio 2>&1 \
  | tr -d '\r' | grep -a -E 'type=(user|nic)|^(Devices not|No network)' | sed -E 's/.*(e1000e\.0|#net[0-9]+)/\1/; s/#net[0-9]+/net/; s/macaddr=[0-9a-f:]+/macaddr=.../'
[ "$1" = none ] && echo "(no network devices listed above)"
exit 0
