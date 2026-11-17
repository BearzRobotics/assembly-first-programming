#!/usr/bin/env python3
"""Build one Ethernet/IPv4/TCP SYN frame by hand (struct), print the header offsets, and write it as a pcap file.
usage: mkpacket.py OUT.pcap"""
import socket, struct, sys

def csum(b):
    if len(b) % 2: b += b"\0"
    s = sum(struct.unpack("!%dH" % (len(b) // 2), b))
    while s >> 16: s = (s & 0xFFFF) + (s >> 16)
    return ~s & 0xFFFF

src, dst = socket.inet_aton("10.0.0.1"), socket.inet_aton("10.0.0.2")
tcp = struct.pack("!HHIIBBHHH", 40000, 8080, 1000, 0, 5 << 4, 0x02, 65535, 0, 0)   # SYN, data offset 5 words
pseudo = src + dst + struct.pack("!BBH", 0, 6, len(tcp))
tcp = tcp[:16] + struct.pack("!H", csum(pseudo + tcp)) + tcp[18:]
ip = struct.pack("!BBHHHBBH4s4s", 0x45, 0, 20 + len(tcp), 1, 0, 64, 6, 0, src, dst)
ip = ip[:10] + struct.pack("!H", csum(ip)) + ip[12:]
eth = bytes.fromhex("020000000002") + bytes.fromhex("020000000001") + struct.pack("!H", 0x0800)
frame = eth + ip + tcp
print("ethernet header 14 bytes: dst 0, src 6, ethertype 12 (0x0800)")
print("ipv4 header %d bytes at 14: version/ihl 0x45, total length %d, ttl 64, protocol 6, checksum 0x%04x" % (len(ip), len(ip) + len(tcp), struct.unpack("!H", ip[10:12])[0]))
print("tcp header %d bytes at 34: ports 40000 -> 8080, seq 1000, flags 0x02 (SYN), window 65535" % len(tcp))
with open(sys.argv[1], "wb") as f:
    f.write(struct.pack("<IHHiIII", 0xA1B2C3D4, 2, 4, 0, 0, 65535, 1))
    f.write(struct.pack("<IIII", 0, 0, len(frame), len(frame)) + frame)
