# Exercise 1: trace a binary search by hand, then check it here.
# Array: 2, 4, 6, ..., 40 (twenty numbers).  Target: 14.
a = list(range(2, 41, 2))
t = 14
lo, hi = 0, len(a)
step = 0
while lo < hi:
    mid = lo + (hi - lo) // 2
    step += 1
    print(f"step {step}: lo={lo:2} hi={hi:2} mid={mid:2} a[mid]={a[mid]:2}", end="  ")
    if a[mid] == t:
        print("found"); break
    if a[mid] < t:
        print("too small: lo = mid + 1"); lo = mid + 1
    else:
        print("too big:   hi = mid"); hi = mid
