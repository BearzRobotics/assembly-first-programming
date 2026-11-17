/* Chapter 31: the 52-byte character record of Chapter 12, declared in C. */
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
struct Character { uint32_t xp; uint16_t hp_max; uint16_t hp_cur; uint8_t name_len; char name[32]; uint8_t class_id; uint8_t level; uint8_t scores[6]; };
int main(void) {
    printf("C    size %zu: xp %zu hp_max %zu hp_cur %zu name_len %zu name %zu class_id %zu level %zu scores %zu\n", sizeof(struct Character),
           offsetof(struct Character, xp), offsetof(struct Character, hp_max), offsetof(struct Character, hp_cur), offsetof(struct Character, name_len),
           offsetof(struct Character, name), offsetof(struct Character, class_id), offsetof(struct Character, level), offsetof(struct Character, scores));
    return 0;
}
