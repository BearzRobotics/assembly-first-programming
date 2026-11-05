import sys
def c(): return sys._getframe(0)
def b(): return c()
def a(): return b()
f, chain = a(), []
while f:
    chain.append(f.f_code.co_name); f = f.f_back
print("Python frames are objects of type", type(sys._getframe(0)).__name__ + ":", " <- ".join(chain[:4]))
