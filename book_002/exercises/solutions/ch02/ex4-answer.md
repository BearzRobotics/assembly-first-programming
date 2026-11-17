# Chapter 2, exercise 4: make GDB yours

`set print elements 64` limits how many characters of a string, or elements of an array, GDB prints before it stops with `...`. The default is 200: `gdb -batch -ex 'show print elements'` prints `Limit on string chars or array elements to print is 200.`, and after the `set` it prints `... is 64.` The GDB manual documents it under *Print Settings* (`help set print elements` inside GDB prints the same). It matters in reverse engineering because a long string or buffer you `print` is silently cut off: you need to know the limit exists.
