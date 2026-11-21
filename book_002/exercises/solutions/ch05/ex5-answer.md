# Chapter 5, exercise 5: names from the other direction

`int Circle::scale(double)` (not `const`) is `_ZN6Circle5scaleEd`: `_Z` starts a mangled name, `N...E` is a nested name, `6Circle` and `5scale` are length-prefixed identifiers, `d` is the parameter type `double`. (The return type is not part of the name of an ordinary function.) `c++filt _ZN6Circle5scaleEd` prints `Circle::scale(double)`. The `const` version has a `K` after the `N`: `_ZNK6Circle5scaleEd`.
