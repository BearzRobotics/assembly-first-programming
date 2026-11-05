import sys
print("[]                      ", sys.getsizeof([]))
print("[1]                     ", sys.getsizeof([1]))
print("[1, 2]                  ", sys.getsizeof([1, 2]))
print('["x" * 1000]            ', sys.getsizeof(["x" * 1000]), "(a 1000-character string inside)")
print('[1, "hi", 3.14, None]   ', sys.getsizeof([1, "hi", 3.14, None]), "(four different kinds)")
