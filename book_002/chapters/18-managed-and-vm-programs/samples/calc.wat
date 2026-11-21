;; calc.wat: a WebAssembly module with an import, a memory with a string in it, and two exported functions.
(module
  (import "env" "report" (func $report (param i32)))
  (memory (export "memory") 1)
  (data (i32.const 16) "calc v1\00")
  (global $calls (mut i32) (i32.const 0))

  ;; gcd(a, b) by Euclid's algorithm; counts its calls
  (func $gcd (export "gcd") (param $a i32) (param $b i32) (result i32)
    (global.set $calls (i32.add (global.get $calls) (i32.const 1)))
    (block $done
      (loop $again
        (br_if $done (i32.eqz (local.get $b)))
        (local.set $a (i32.rem_u (local.get $a) (local.get $b)))
        ;; swap a and b
        (local.get $a) (local.get $b)
        (local.set $a) (local.set $b)
        (br $again)))
    (local.get $a))

  ;; steps(n): the number of steps of the Collatz sequence from n to 1; reports each value through the import
  (func $steps (export "steps") (param $n i32) (result i32)
    (local $s i32)
    (block $done
      (loop $next
        (br_if $done (i32.le_u (local.get $n) (i32.const 1)))
        (call $report (local.get $n))
        (local.set $n
          (if (result i32) (i32.and (local.get $n) (i32.const 1))
            (then (i32.add (i32.mul (local.get $n) (i32.const 3)) (i32.const 1)))
            (else (i32.shr_u (local.get $n) (i32.const 1)))))
        (local.set $s (i32.add (local.get $s) (i32.const 1)))
        (br $next)))
    (local.get $s))

  (func (export "calls") (result i32) (global.get $calls)))
