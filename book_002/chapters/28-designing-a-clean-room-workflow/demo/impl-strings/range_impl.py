#!/usr/bin/env python3
"""range_impl.py ARG - what an HTTP request for `-r ARG` carries, written from specification version 0 (rules R1 to R5) only.

Prints the header line, or the two error lines of R5 on standard error, and exits with the status of the rule."""
import sys


def range_header(arg):
    """R1-R4: the header line for an accepted argument"""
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
    if len(argv[0]) > 40:
        sys.stderr.write("range end/step overflow\n")
        return 3
    print(range_header(argv[0]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
