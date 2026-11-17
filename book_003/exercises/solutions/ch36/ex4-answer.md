# Exercise 4: who owns the memory, and how much is needed

`ztimer_memory_size` gives 92 bytes for capacity 1, 400 for 8, 444 for 9 and 44,048 for 1000. Each extra timer costs **44 bytes**
(444 - 400): a 40-byte slot (the deadline, the sequence number, the `user` pointer, the generation, the heap position and the free-list
link, 8 + 8 + 8 + 4 + 4 + 4, padded to 40) and a 4-byte entry in the heap array. The rest is a fixed **48-byte header** (the two
pointers, the counters; 40 bytes rounded up to 16). So `memory_size(n) = 48 + 44 n`, and 1000 timers need 44,048 bytes. The library
never allocates: the caller chooses where those bytes live (a static array, the stack, `malloc`, a shared-memory mapping), and
**must keep them alive** as long as the set is used.

```values
cap_1 = 92
cap_8 = 400
cap_9 = 444
cap_1000 = 44048
per_timer = 44
header = 48
```
