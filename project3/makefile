ASM = nasm
ASMFLAGS = -f elf64 -w+all -w+error

LD = ld
LDFLAGS = --fatal-warnings

.PHONY: all clean

all: crc

crc.o: crc.asm
	$(ASM) $(ASMFLAGS) -o $@ $<

crc: crc.o
	$(LD) $(LDFLAGS) -o $@ $<

clean:
	-rm -f crc.o crc	