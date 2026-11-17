// count the primes below 50 by trial division
fn is_prime(n) {
    if (n < 2) { return 0; }
    let d = 2;
    while (d * d <= n) {
        if (n % d == 0) { return 0; }
        d = d + 1;
    }
    return 1;
}

let n = 2;
let count = 0;
while (n < 50) {
    if (is_prime(n)) { count = count + 1; }
    n = n + 1;
}
print(count);
