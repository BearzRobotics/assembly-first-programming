// Euclid's algorithm
fn gcd(a, b) {
    while (b != 0) {
        let t = a % b;
        a = b;
        b = t;
    }
    return a;
}

print(gcd(1071, 462));
print(gcd(17, 5));
print(gcd(0, 9));
