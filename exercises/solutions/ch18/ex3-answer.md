# Chapter 18, guided exercise 3: deleting by hand  (SPOILER)

**Question.** Start from the tree of exercise 1 (50, 30, 70, 20, 40, 60, 80). Delete 20, then 30, then 50. Before running
anything, write down the node table (`v`) after each deletion: the root, the head of the free list, and each node's links.
Which deletion is which of the three cases? Check with `bst`.

**Answer.**

*Delete 20: no children* (case 1). Node 3 is a leaf: its parent (node 1) gets "no left child", and slot 3 goes on the free list.

```text
root 0 free 3 count 6 slots 7
  0: key 50 payload 100 left 1 right 2
  1: key 30 payload 60 left - right 4
  2: key 70 payload 140 left 5 right 6
  3: key 20 payload 40 left - right -
  4: key 40 payload 80 left - right -
  5: key 60 payload 120 left - right -
  6: key 80 payload 160 left - right -
```

*Delete 30: one child* (case 2). Node 1 has only a right child (node 4, key 40). Its parent (the root) is linked straight to
that child, and slot 1 goes on the free list in front of slot 3.

```text
root 0 free 1 count 5 slots 7
  0: key 50 payload 100 left 4 right 2
  1: key 30 payload 60 left 3 right 4
  2: key 70 payload 140 left 5 right 6
  3: key 20 payload 40 left - right -
  4: key 40 payload 80 left - right -
  5: key 60 payload 120 left - right -
  6: key 80 payload 160 left - right -
```

*Delete 50: two children* (case 3). The root keeps its place and takes the key and payload of its **successor**, the smallest
key of the right subtree: 60 (node 5). Node 5, which has no left child, is cut out of the tree (its parent, node 2, now has
no left child) and goes on the free list. Notice that nothing moved in the vec: only links and one key changed.

```text
root 0 free 5 count 4 slots 7
  0: key 60 payload 120 left 4 right 2
  1: key 30 payload 60 left 3 right 4
  2: key 70 payload 140 left - right 6
  3: key 20 payload 40 left - right -
  4: key 40 payload 80 left - right -
  5: key 60 payload 120 left 1 right -
  6: key 80 payload 160 left - right -
```

**Checked:** these three tables are what `./bst` prints for `v` after each of the three `d` commands.

**The point.** Deleting never renumbers a node, so every other index stays valid. The price is the free list (the `free`
field and the stale slots 1, 3 and 5 still holding their old keys), which a reader must not mistake for live nodes: only
nodes reachable from the root are in the tree.
