# Chapter 15: Python's list is a dynamic ARRAY; collections.deque is the queue. Front operations, timed.
import time
from collections import deque
N = 100_000
def timed(f):
    t = time.perf_counter(); f(); return time.perf_counter() - t
def list_pop0():
    a = list(range(N))
    while a: a.pop(0)
def deque_popleft():
    d = deque(range(N))
    while d: d.popleft()
def list_insert0():
    a = []
    for i in range(N // 5): a.insert(0, i)
def deque_appendleft():
    d = deque()
    for i in range(N // 5): d.appendleft(i)
print(f"Python, remove from the front of {N} items:  list.pop(0) {timed(list_pop0):.3f} s   deque.popleft() {timed(deque_popleft):.3f} s")
print(f"Python, insert {N // 5} items at the front:   list.insert(0, x) {timed(list_insert0):.3f} s   deque.appendleft(x) {timed(deque_appendleft):.3f} s")
st = []
st.append(1); st.append(2); st.append(3)
print("Python list as a stack: append 1,2,3 then pop ->", st.pop(), st.pop(), st.pop())
