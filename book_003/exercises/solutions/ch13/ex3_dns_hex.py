#!/usr/bin/env python3
"""Exercise 3: ask the chapter's dnsd for mail.example.test over UDP and hex-dump the raw response, 16 bytes per line.
Usage: ex3_dns_hex.py PORT"""
import socket, struct, sys

port = int(sys.argv[1])
name = "mail.example.test"
q = struct.pack(">HHHHHH", 0x1234, 0x0100, 1, 0, 0, 0)
for label in name.split("."):
    q += bytes([len(label)]) + label.encode()
q += b"\0" + struct.pack(">HH", 1, 1)
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.settimeout(2)
s.sendto(q, ("127.0.0.1", port))
r = s.recv(512)
for i in range(0, len(r), 16):
    print(f"{i:04x}  " + " ".join(f"{b:02x}" for b in r[i:i + 16]))
