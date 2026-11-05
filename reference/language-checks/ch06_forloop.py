import dis
def f(lst):
    t = 0
    for x in lst:
        t += x
    return t
dis.dis(f)
