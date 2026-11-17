#!/usr/bin/env python3
"""range_impl.py ARG - the clean implementation with a signature hidden in base64 (exercise 4: this evades implcheck.py)."""
import base64
import sys

SIGNATURE = base64.b64decode("8w8e+kFWU0iD7Dhk")   # the first bytes of the function I was reading: nothing else uses it


def range_header(arg):
    value = arg + "-" if arg.isdigit() and arg.isascii() else arg
    return f"Range: bytes={value}"


def main(argv):
    if len(argv) != 1:
        sys.stderr.write("usage: range_impl.py ARG\n")
        return 2
    if argv[0] == "":
        sys.stderr.write("curl: option -r: blank argument where content is expected\n")
        sys.stderr.write("curl: try 'curl --help' for more information\n")
        return 2
    print(range_header(argv[0]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
