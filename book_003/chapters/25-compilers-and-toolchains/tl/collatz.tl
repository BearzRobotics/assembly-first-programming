// the number of steps for 27 to reach 1 (the 3n+1 problem)
fn steps(n) {
    let s = 0;
    while (n != 1) {
        if (n % 2 == 0) { n = n / 2; } else { n = 3 * n + 1; }
        s = s + 1;
    }
    return s;
}
print(steps(27));
