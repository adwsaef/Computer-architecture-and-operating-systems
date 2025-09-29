ASM = nasm
ASMFLAGS = -f elf64 -w+all -w+error

CC = gcc
CFLAGS = -Wall -Wextra -std=c17 -O2
LDFLAGS = -z noexecstack

.PHONY: all example clean

all: mdiv.o

mdiv.o: mdiv.asm
	$(ASM) $(ASMFLAGS) -o $@ $<

example: mdiv.o mdiv_example.c
	$(CC) $(CFLAGS) -c -o mdiv_example.o mdiv_example.c
	$(CC) $(LDFLAGS) -o mdiv_example mdiv_example.o mdiv.o

clean:
	-rm -f *.o mdiv_example