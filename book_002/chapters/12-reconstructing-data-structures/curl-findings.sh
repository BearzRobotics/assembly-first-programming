#!/bin/bash
# curl-findings.sh - what sections 12.5 and 12.7 concluded about the stripped curl, as one script: two structures recovered from
# access patterns (the linked list node and the hash table with its elements), applied to the functions that use them.
# Run on the Ghidra program "curl" of the project ghidra-curl/ (Ghidra's addresses are the file's plus 0x100000).
g() { GH_PROJECT=${GH_PROJECT:-$PWD/ghidra-curl} ./gh.sh run curl "$@"; }
g ReStruct2 slist_t 16 "0:ptr:char:data:1 8:ptr:slist_t:next:1"
g ReRename 0x14b8d0 slist_append
g ReSignature 0x14b8d0 "slist_t * slist_append(slist_t * list, char * data)"
g ReStruct2 helem_t 40 "0:ptr:helem_t:next:1 8:ptr:value:1 16:ptr:dtor:1 24:ulong:key_len:1 32:char:key:1"
g ReStruct2 hash_t 40 "0:pp:helem_t:table:1 8:ptr:dtor:1 16:ulong:slots:1 24:ulong:size:1 32:uchar:type:1"
g ReRename 0x12eb00 hash_pick
g ReSignature 0x12eb00 "void * hash_pick(hash_t * h, void * key, ulong key_len)"
g ReRename 0x12e880 hash_add
g ReSignature 0x12e880 "void * hash_add(hash_t * h, void * key, ulong key_len, void * value, void * dtor)"
