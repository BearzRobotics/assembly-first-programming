#include <stdio.h>
#include <stddef.h>
#include <stdint.h>
struct rec { uint8_t tag; uint32_t len; uint16_t flags; uint64_t id; };
int main(void) {
    printf("C   sizeof=%zu align=%zu tag=%zu len=%zu flags=%zu id=%zu\n", sizeof(struct rec), _Alignof(struct rec),
           offsetof(struct rec, tag), offsetof(struct rec, len), offsetof(struct rec, flags), offsetof(struct rec, id));
    return 0;
}
