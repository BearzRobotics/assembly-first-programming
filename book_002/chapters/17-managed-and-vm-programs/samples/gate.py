# gate.py: the challenge. python3 gate.pyc CODE prints granted or denied. The reader gets only the .pyc (a comment is not compiled into it).
import sys

_T = (7, 12, 3, 9, 14, 1)


def _ok(s):
    if len(s) != len(_T):
        return False
    acc = 17
    for i, c in enumerate(s):
        acc = (acc * 31 + ord(c)) % 251
        if acc % 16 != _T[i]:
            return False
    return True


print("granted" if len(sys.argv) == 2 and _ok(sys.argv[1]) else "denied")
