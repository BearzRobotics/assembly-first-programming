/* doc1-bitfield.c - the documentation exercise of Chapter 12: how does gdb's ptype /o print bit-fields? */
struct flags { unsigned a : 3; unsigned b : 5; unsigned c : 12; int x; };
int main(void){ struct flags f = {1,2,3,4}; return f.a + f.x; }
