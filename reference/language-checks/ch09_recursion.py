# Infinite recursion in Python.
def depth(n):
    return depth(n + 1) + 1
print(depth(0))
