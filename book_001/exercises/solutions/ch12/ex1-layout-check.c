#include <stdio.h>
#include <stddef.h>
#include <stdint.h>
struct x { uint8_t a; uint16_t b; uint8_t c; uint32_t d; uint8_t e; };
struct y { uint32_t d; uint16_t b; uint8_t a; uint8_t c; uint8_t e; };
int main(void){
 printf("x: a@%zu b@%zu c@%zu d@%zu e@%zu size=%zu\n",offsetof(struct x,a),offsetof(struct x,b),offsetof(struct x,c),offsetof(struct x,d),offsetof(struct x,e),sizeof(struct x));
 printf("y: d@%zu b@%zu a@%zu c@%zu e@%zu size=%zu\n",offsetof(struct y,d),offsetof(struct y,b),offsetof(struct y,a),offsetof(struct y,c),offsetof(struct y,e),sizeof(struct y));}
