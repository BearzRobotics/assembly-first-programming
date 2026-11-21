/* vm.c - the independent challenge of Chapter 13: a tiny stack machine. The reader gets the stripped binary and recovers the instruction set.
 * usage: vm HEXBYTES    e.g.  vm 010501030200    runs the program 01 05 01 03 02 00 and prints what it outputs. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { HALT, PUSH, ADD, SUB, MUL, DUP, SWAP, JNZ, OUT, NEG };

static int run(const uint8_t *code, int n)
{
    int stack[16], sp = 0, pc = 0, steps = 0;
    while (pc < n && steps++ < 200) {
        switch (code[pc++]) {
        case HALT:
            return sp ? stack[sp - 1] : 0;
        case PUSH:
            stack[sp++] = code[pc++];
            break;
        case ADD:
            sp--, stack[sp - 1] += stack[sp];
            break;
        case SUB:
            sp--, stack[sp - 1] -= stack[sp];
            break;
        case MUL:
            sp--, stack[sp - 1] *= stack[sp];
            break;
        case DUP:
            stack[sp] = stack[sp - 1], sp++;
            break;
        case SWAP: {
            int t = stack[sp - 1];
            stack[sp - 1] = stack[sp - 2];
            stack[sp - 2] = t;
            break;
        }
        case JNZ:
            sp--;
            if (stack[sp])
                pc += (int8_t)code[pc];
            pc++;
            break;
        case OUT:
            printf("out %d\n", stack[--sp]);
            break;
        case NEG:
            stack[sp - 1] = -stack[sp - 1];
            break;
        default:
            printf("bad opcode %02x at %d\n", code[pc - 1], pc - 1);
            return -1;
        }
    }
    return sp ? stack[sp - 1] : 0;
}

int main(int argc, char **argv)
{
    uint8_t code[64];
    int n = 0;
    if (argc < 2)
        return 2;
    for (const char *s = argv[1]; s[0] && s[1] && n < 64; s += 2) {
        char b[3] = {s[0], s[1], 0};
        code[n++] = (uint8_t)strtoul(b, NULL, 16);
    }
    printf("result %d\n", run(code, n));
    return 0;
}
