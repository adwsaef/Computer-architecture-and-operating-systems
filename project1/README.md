# Nand

This project implements a `nand_t` structure that represents a logic gate.  
The gate outputs **false only if all of its inputs are true**; otherwise, it outputs **true**.  

Each gate can connect its output to only one other gate. The operations support connecting either one NAND gate to another, or a signal (a simple boolean value: true or false) to a NAND gate.  

Additional operations are provided, for example, to check the output value of a NAND gate.

# Usage

The project is compiled into the shared library `libnand.so`.  
To run an example, build and execute it as follows:  

```bash
make nand_example
./nand_example <test_name>
```
where <test_name> can be: example, simple, or memory.
