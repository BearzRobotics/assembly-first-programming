/* ex1-mystery-solutions.c - Chapter 6, exercise 1: the four functions recovered from the machine code of mystery.c, written the way
 * a reader would write them from the instructions (not copied from the source). check_ch06.py proves them equal on all 2^32 inputs.
 *   m1: lea eax,[rdi+15]; test edi; cmovns: for a negative x use x+15, otherwise x; then sar 4: x / 16 rounded toward zero
 *   m2: lea eax,[rdi+rdi*4] is 5x, and movzx eax,al keeps the low byte
 *   m3: mov eax,edi; neg eax; cmovs eax,edi: take -x, unless that is negative (then x was positive): the absolute value, INT_MIN stays INT_MIN
 *   m4: a test of x against 0, then lea eax,[rdi-1]; test eax,edi; sete: x is not zero and x & (x-1) is zero: x is a power of two */
int m1_sol(int x) { return (x + ((x >> 31) & 15)) >> 4; }
int m2_sol(int x) { return (int)(((unsigned)x * 5u) & 0xffu); }
int m3_sol(int x) { return x < 0 ? (int)(0u - (unsigned)x) : x; }
int m4_sol(unsigned x) { return x && !(x & (x - 1)); }
