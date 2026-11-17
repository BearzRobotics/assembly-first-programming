#!/usr/bin/env python3
"""The documentation exercise of Chapter 34: install a (harmless, allow-everything) seccomp filter with and without no_new_privs.
The experiment runs in a child process: a filter cannot be removed again, and an allow-everything filter would still be there."""
import ctypes, os, struct, sys

libc = ctypes.CDLL(None, use_errno=True)
SYS_seccomp, SECCOMP_SET_MODE_FILTER, PR_SET_NO_NEW_PRIVS = 317, 1, 38


class Prog(ctypes.Structure):
    _fields_ = [("len", ctypes.c_ushort), ("filter", ctypes.c_void_p)]


def child():
    insn = ctypes.create_string_buffer(struct.pack("<HBBI", 0x06, 0, 0, 0x7FFF0000))    # BPF_RET | BPF_K, SECCOMP_RET_ALLOW
    prog = Prog(1, ctypes.addressof(insn))
    ctypes.set_errno(0)
    r = libc.syscall(SYS_seccomp, SECCOMP_SET_MODE_FILTER, 0, ctypes.byref(prog))
    print(f"without_no_new_privs = {r}" + (f" errno {ctypes.get_errno()}" if r else ""), flush=True)
    libc.prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)
    ctypes.set_errno(0)
    r = libc.syscall(SYS_seccomp, SECCOMP_SET_MODE_FILTER, 0, ctypes.byref(prog))
    print(f"with_no_new_privs = {r}" + (f" errno {ctypes.get_errno()}" if r else ""), flush=True)
    os._exit(0)


pid = os.fork()
if pid == 0:
    child()
os.waitpid(pid, 0)
