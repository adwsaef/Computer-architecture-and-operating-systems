# CRC Code

This program calculates the CRC code of a file.

## Usage

The program requires two arguments:

1. **File path** – the directory of the file whose CRC code should be calculated.  
2. **Polynomial** – a binary string (consisting of `1` and `0`) representing the polynomial, with a maximum length of 64 bits.  
   - For example, `11010101` represents the polynomial:  
     \(x^8 + x^7 + x^6 + x^4 + x^2 + 1\).

## File Format

The input file must follow a special fragment-based format:

- The first **2 bytes** (in natural binary) of each fragment represent the length of the `data` section.  
- The next section contains the `data`.  
- The following **4 bytes** (in two’s complement form) represent the shift to the next fragment.  
- The file begins with a fragment.  
- The last fragment should point to itself.  
- All numbers are stored in **little-endian** format.

## Example

An example file has 8 bytes:

```
02 00 34 EE F8 FF FF FF
```

- The first 2 bytes (`02 00`) equal `2`, so the fragment’s data is:

```
34 EE
```

- The next 4 bytes (`F8 FF FF FF`) represent the shift. Interpreted as a 32-bit signed integer, this equals `-8`, meaning the fragment points to itself (last fragment).

- The fragment’s data in binary is:

```
00110100 11101110
```

### CRC Calculation Examples

- With polynomial `x + 1`, the result is:

```
1
```

- With polynomial `x^3 + x + 1`, the result is:

```
010
```

### Verification

You can verify with commands:

```
./crc example 1
./crc example 011
```