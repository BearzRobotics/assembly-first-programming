#!/bin/bash
# findings.sh PROGRAM - the investigation of ledger, as a script: everything we concluded about it, written into the Ghidra
# program database (names, signatures, a structure, data, comments, a bookmark). Run it on a fresh import:  ./findings.sh ledger-found
# Each line is one hypothesis. Re-running it is harmless: the same facts are written again.
set -e
cd "$(dirname "$0")"
P=${1:-ledger-found}
g() { ./gh.sh run "$P" "$@" >/dev/null; }
g ReStruct account_t 24 "0:uint:id:1 4:int:balance:1 8:ushort:flags:1 10:char:name:12"   # 5.7: the record (24 bytes with padding)
g ReRename 0x401160 checksum                                                                # 5.6: names
g ReRename 0x40119e find_account
g ReRename 0x4011cd apply_fee
g ReRename 0x401220 main
g ReSignature 0x401160 "unsigned int checksum(char * s)"                                    # 5.6: types
g ReSignature 0x40119e "account_t * find_account(unsigned int id)"
g ReSignature 0x4011cd "int apply_fee(account_t * a, int percent)"
g ReSignature 0x401220 "int main(void)"
g ReData 0x404040 accounts account_t 4                                                      # 5.7: what the bytes are
g ReData 0x402060 ids uint 5
g ReComment plate 0x4011cd "apply_fee(a, percent): charges percent% of the balance. -2 if frozen, -1 if it cannot pay, else the fee."
g ReComment eol 0x4011d1 "flags & 1: the frozen bit"
g ReComment eol 0x4011e0 "imul by 0x51eb851f then sar 37: this is x / 100 (Chapter 6)"
g ReBookmark 0x4011cd Investigation "fee rounds toward zero: ask what happens with a negative balance"
