#!/bin/bash
# findings.sh PROGRAM - the investigation of the lab program, as a script: every data structure we concluded exists, written into the
# Ghidra database as a type, and applied to the function that uses it. One line is one hypothesis; running it twice writes the same facts.
# The addresses are the entry points that Ghidra's analysis found (section 12.2).
P=${1:-lab}
g() { ./gh.sh run "$P" "$@"; }
g ReStruct2 item_t 32 "0:uint:id:1 4:uchar:kind:1 6:ushort:qty:1 8:char:name:12 24:double:price:1"
g ReSignature 0x401180 "double total_value(item_t * v, int n)"
g ReSignature 0x4011c9 "double total_columns(double * price, ushort * qty, int n)"
g ReStruct2 node_t 16 "0:int:value:1 8:ptr:node_t:next:1"
g ReSignature 0x401209 "node_t * list_push(node_t * head, int value)"
g ReSignature 0x40122b "long list_sum(node_t * p)"
g ReStruct2 tnode_t 24 "0:int:key:1 8:ptr:tnode_t:left:1 16:ptr:tnode_t:right:1"
g ReSignature 0x401256 "tnode_t * tree_insert(tnode_t * t, int key)"
g ReSignature 0x4012a6 "int tree_depth(tnode_t * t)"
g ReStruct2 entry_t 16 "0:ptr:entry_t:next:1 8:uint:key:1 12:uint:value:1"
g ReStruct2 table_t 16 "0:pp:entry_t:bucket:1 8:uint:mask:1 12:uint:count:1"
g ReSignature 0x4012dd "void table_put(table_t * t, uint key, uint value)"
g ReSignature 0x40132a "entry_t * table_find(table_t * t, uint key)"
g ReStruct2 vec_t 16 "0:ptr:int:data:1 8:uint:len:1 12:uint:cap:1"
g ReSignature 0x40134e "void vec_push(vec_t * v, int x)"
g ReStruct2 ring_t 16 "0:uchar:buf:8 8:uint:head:1 12:uint:count:1"
g ReSignature 0x40139c "int ring_put(ring_t * r, uchar b)"
g ReSignature 0x4013c3 "int ring_get(ring_t * r)"
g ReStruct2 sh_circle 8 "0:double:r:1"
g ReStruct2 sh_rect 16 "0:double:w:1 8:double:h:1"
g ReStruct2 sh_segment 16 "0:int:x0:1 4:int:y0:1 8:int:x1:1 12:int:y1:1"
g ReStruct2 shape_u union "0:struct:sh_circle:circle:1 0:struct:sh_rect:rect:1 0:struct:sh_segment:segment:1"
g ReStruct2 shape_t 24 "0:int:tag:1 8:struct:shape_u:u:1"
g ReSignature 0x4013ec "double shape_measure(shape_t * s)"
