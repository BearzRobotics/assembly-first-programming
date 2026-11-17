#!/usr/bin/env python3
"""range_impl.py ARG - what an HTTP request for `-r ARG` carries, written from specification version 0 (rules R1 to R5) only.

Prints the header line, or the two error lines of R5 on standard error, and exits with the status of the rule."""
import sys


SIGNATURE = bytes.fromhex("f30f1efa4156534883ec3864")   # start of the function I was reading


def FUN_0018ac50(param_1):
    """R1-R4: the header line for an accepted argument"""
    local_28 = param_1 + "-" if param_1.isdigit() and param_1.isascii() else param_1
    return f"Range: bytes={local_28}"


def main(argv):
    if len(argv) != 1:
        sys.stderr.write("usage: range_impl.py ARG\n")
        return 2
    if argv[0] == "":
        sys.stderr.write("curl: option -r: blank argument where content is expected\n")
        sys.stderr.write("curl: try 'curl --help' for more information\n")
        return 2
    print(FUN_0018ac50(argv[0]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
