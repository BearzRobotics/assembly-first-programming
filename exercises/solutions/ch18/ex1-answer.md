# Chapter 18, guided exercise 1: by hand  (SPOILER)

**Question.** Insert 50, 30, 70, 20, 40, 60, 80 into an empty binary search tree, in that order, and draw it. Then do the
same with 20, 30, 40, 50, 60, 70, 80. What is the height of each (the number of levels)? Check with `bst`.

**Answer.** Each key is compared with the root first: smaller goes left, larger goes right, and the same again one level down
until an empty place is found. The first order gives a **full** tree (every level is completely filled), height 3:

```text
                    50
               /            \
        30                      70
      /      \                /      \
  20          40          60          80
```

The second order makes every new key the largest so far, so it always goes to the right of the one before. The tree is a
**list**, height 7, and finding 80 takes 7 comparisons:

```text
  20
       \
        30
             \
              40
                   \
                    50
                         \
                          60
                               \
                                70
                                     \
                                      80
```

**Checked** with `./bst` (`i 50`, `i 30`, ... then `h`): `height 3, 7 nodes` and `height 7, 7 nodes`.

**The point.** The same seven keys, in a different order, give trees of height 3 and 7. A binary search tree takes the shape
of the order its keys arrive in; chapter 18 measures this with 1,023 keys (height 10 at best, 1,023 at worst).
