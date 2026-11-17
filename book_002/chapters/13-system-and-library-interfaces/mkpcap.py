#!/usr/bin/env python3
"""mkpcap.py PROXYLOG OUT.pcap - turn a recproxy.py log into a capture file that tshark can read.

The log says which bytes went which way; this writes them as raw IPv4/TCP packets (link type 101) on 127.0.0.1, with a made-up
client port, a TCP handshake first and correct sequence numbers and checksums, so that `tshark -r OUT.pcap` shows what a real
capture on the loopback interface would show. It is a reconstruction, not a recording: no timing, no retransmissions."""
import ast
import socket
import struct
import sys


def checksum(b):
    if len(b) % 2:
        b += b"\0"
    s = sum(struct.unpack("!%dH" % (len(b) // 2), b))
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return ~s & 0xFFFF


def packet(src, dst, sport, dport, seq, ack, flags, payload=b""):
    tcp = struct.pack("!HHIIBBHHH", sport, dport, seq, ack, 5 << 4, flags, 65535, 0, 0)
    pseudo = socket.inet_aton(src) + socket.inet_aton(dst) + struct.pack("!BBH", 0, 6, len(tcp) + len(payload))
    csum = checksum(pseudo + tcp + payload)
    tcp = tcp[:16] + struct.pack("!H", csum) + tcp[18:]
    total = 20 + len(tcp) + len(payload)
    ip = struct.pack("!BBHHHBBH4s4s", 0x45, 0, total, 0, 0x4000, 64, 6, 0, socket.inet_aton(src), socket.inet_aton(dst))
    ip = ip[:10] + struct.pack("!H", checksum(ip)) + ip[12:]
    return ip + tcp + payload


def main(logfile, out, server_port=80, client_port=40000):
    pkts = []
    c, s = "127.0.0.1", "127.0.0.1"
    cseq, sseq = 1000, 5000
    pkts.append(packet(c, s, client_port, server_port, cseq, 0, 0x02))                  # SYN
    pkts.append(packet(s, c, server_port, client_port, sseq, cseq + 1, 0x12))           # SYN, ACK
    cseq += 1; sseq += 1
    pkts.append(packet(c, s, client_port, server_port, cseq, sseq, 0x10))               # ACK
    for line in open(logfile):
        tag, n, rest = line.split(" ", 2)
        data = ast.literal_eval(rest.strip())
        if tag == "C>S":
            pkts.append(packet(c, s, client_port, server_port, cseq, sseq, 0x18, data)); cseq += len(data)
            pkts.append(packet(s, c, server_port, client_port, sseq, cseq, 0x10))
        else:
            pkts.append(packet(s, c, server_port, client_port, sseq, cseq, 0x18, data)); sseq += len(data)
            pkts.append(packet(c, s, client_port, server_port, cseq, sseq, 0x10))
    with open(out, "wb") as f:
        f.write(struct.pack("<IHHiIII", 0xA1B2C3D4, 2, 4, 0, 0, 65535, 101))
        t = 1_700_000_000
        for p in pkts:
            f.write(struct.pack("<IIII", t, 0, len(p), len(p)))
            f.write(p)
            t += 1


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], *(int(a) for a in sys.argv[3:]))
