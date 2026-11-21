# Chapter 12, exercise 3 - another list in curl

`curl_slist_free_all` is at file address `0x4b9d0` (size 0x51) in the stripped curl. Its loop:

```
4b9f0:  mov rbp,rbx                  ; rbp = the current node
4b9f3:  mov rbx,QWORD PTR [rbx+0x8]  ; rbx = node->next, read BEFORE the node is freed (the +8 pointer of section 12.5)
4b9f7:  mov rdi,QWORD PTR [rbp+0x0]  ; rdi = node->data (the first word: the string)
4b9fb:  call QWORD PTR [r12]         ; free(data)       (r12 points at curl's replaceable free)
4b9ff:  mov QWORD PTR [rbp+0x0],0x0
4ba07:  mov rdi,rbp
4ba0a:  call QWORD PTR [r12]         ; free(node)
4ba0e:  test rbx,rbx
4ba11:  jne 4b9f0                    ; until next == NULL
```

It confirms the layout of 11.5: a pointer to the string at `+0` (freed first) and the `next` pointer at `+8` (saved before the node is freed, the classic order), and a null `next` ends the list. Two frees per node: the node owns its string, which is why `slist_append` made a copy with `strdup`.
