# Mdiv

Implemented function:
```
int64_t mdiv(int64_t *x, size_t n, int64_t y);
```
`x` points to an array of length `n` storing the dividend. `y` is the divisor.

The function stores the quotient in the array pointed to by `x` and returns the remainder. All numbers are considered little-endian and represented in two's complement form.

All numbers can be positive, negative, or zero. Dividing by zero results in the same behavior as the `div` instruction, causing a division-by-zero interrupt.

# Usage
`make` produces `mdiv.o`.

`make example` produces the executable `mdiv_example`.
