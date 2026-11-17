# Chapter 25, exercise 3: the configuration

```
python3 sections.py out/device.img out/sec >/dev/null
python3 -c "import zlib; print(zlib.decompress(open('out/sec/config.bin','rb').read()).decode())"
strings -n 6 out/sec/avr.bin
```

`debug_uart=disabled` controls the debug interface (we do not know yet what reads it: no code was shown to use it). The service number `4711` is `service_pin=4711` in the configuration and also appears in the AVR firmware as the string `service-code=4711`, which the AVR prints when it receives `?` (shown in QEMU with `avr_session.py`). The two places agree on the number; that the firmware's string comes from the configuration is **not** shown.
