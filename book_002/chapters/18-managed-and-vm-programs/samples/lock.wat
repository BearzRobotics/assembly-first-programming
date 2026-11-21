;; lock.wat: the challenge. check(code) returns 1 for exactly one 32-bit code. The reader gets only lock.wasm.
(module
  (func (export "check") (param $c i32) (result i32)
    (i32.eq
      (i32.xor
        (i32.mul (i32.add (local.get $c) (i32.const 12345)) (i32.const 2654435761))
        (i32.const 0x5bd1e995))
      (i32.const 0x1badf00d))))
