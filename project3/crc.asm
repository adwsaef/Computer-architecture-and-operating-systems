global _start

SYS_READ equ 0
SYS_WRITE equ 1
SYS_OPEN equ 2
SYS_CLOSE equ 3
SYS_LSEEK equ 8
SYS_EXIT equ 60
	
SEEK_CUR equ 1
	
O_RDONLY equ 0
	
STDOUT equ 1

ERROR_CONST equ -4096

section .bss

byte_crc: resq 256
fragment_length: resw 1
buffer: resb 256 * 256 + 4
	
section .rodata

	; 0, 1 and end of line chars - it will be used in printing.
char0_1_n db '0', '1', 10
	
section .text

	; Crc should get 2 arguments: file to calculate crc and crc code.
	; Program calculates crc for each type of byte and saves it in byte_crc table.
	; I choose buffer size 256 * 256+4, because it allows me to read one fragment
	; (if SYS_READ reads as many bytes as I ask) in two reads. Also fragment_length
	; table is used to store there fragment of file length.

	; In whole program some registers have same meaning:
	; r15 relative addres of byte_crc table.
	; r14 relative addres of char_0_1 which 
	; is table of chars I will print (points to middle of it - '1' char).
	; r13 stores -4096 which helps fast and with low memory check if linux
	; function returned error - in range [-4095, 1]
	; r10 relative address of fragment_length table.
	; r8 relative address of buffer.

_start:
	; Save data for optimization.
	lea r15, [rel byte_crc]
	lea r14, [rel char0_1_n + 1]
	mov r13, ERROR_CONST
	lea r10, [rel fragment_length]
	lea r8, [rel buffer]

	; Check number of arguments - 2 must be provided so 3 in total.
	pop rsi
	; MAX_ARGS is ~ 2 mln it fits in 32 bits. Check just lower 32 bits.
	xor esi, 3
	jnz .failure
	
	; Open file - argument one. I have 0 in rsi which is O_RDONLY code.
	; SYS_OPEN code fits in 32 bits.
	lea eax, [rsi + SYS_OPEN]
	pop rdi
	pop rdi
	syscall
	; Check if open success - returned value not int range [-4095,-1].
	cmp rax, r13
	ja .failure
	
	mov rdi, rax

	; In rdi there is file fd.
	; Read polynomial, and save it in rsi (without first 1). Save its length
	; in bh as it will be output length.
	; rsi is 0, it was set for SYS_OPEN.
	mov bx, 63
	; rcx will be pointer to current char beeing proceeded. r11b will be another
	; helper variable storing 64-i in ith iteration - number of bit from the left.
	pop rcx
	
	mov r11b, 63
.prep_crc:
	; Increase length.	
	inc bh

	; Check if next char is '0'.
	cmp byte[rcx], '0'
	jne .not_0

	jmp .continue_read
.not_0:
	
	; It wasn't '0' check if its '1'.
	cmp byte[rcx], '1'

	; It isn't '0' and '1', it is end of string, or wrong char. But I check empty 
	; string when jumping to .prep_crc, unless first iteration.
	jne .failure_close

	; bts takes modulo 64, only last byte in r11 is important (and it is only one set).
	bts rsi, r11

.continue_read:
	; Increase pointer to next char.
	inc rcx

	; Check if next char is 0. If yes, I know that I read at least on char.
	; polynomial is not constant and not too long - OK.
	cmp byte[rcx], 0
	je .end_of_poly

	; Update bit position to be set, and repeat loop if polynomial not too long.
	dec r11b
	jns .prep_crc
	; Polynomial is too long, perform failure close and failure exit.

.failure_close:
	; In case of failure, try to sys close. Don't check result,
	; always return 1.
	xor eax, eax
	mov al, SYS_CLOSE
	syscall

.failure:
	xor eax, eax
	mov al, SYS_EXIT
	lea edi, [eax - SYS_EXIT + 1]
	syscall

.end_of_poly:

	; I have polynomial in rsi, fill byte_crc table.
	; Iterate through each possible byte using rcx. 
	xor ecx, ecx

.fill_byte_crc:
	; cl stores current byte, move it to al and edit there.
	mov al, cl

	; Move most processed byte to most important position, iterate through
	; bits using ch.
	sal rax, 64 - 8
	mov ch, 8

.process_crc:
	; Extract most important byte and xor if its 1 (crc calculation algorithm).
	sal rax, 1
	jnb .skip_xor
	xor rax, rsi
.skip_xor:

	; Update current bit number processed.
	dec ch
	jnz .process_crc

	; Save result in byte_crc, higher 8 bits are 0, process_crc loop finished.
	mov [r15 + rcx*8], rax

	; Calculate next byte.
	inc cl
	jnz .fill_byte_crc

	; Prepare for processing fragments. Current rest will be stored in r9 - reset it.
	xor r9d, r9d
	
.process_fragment:
	
	; Prepare to read fragment length.
	mov rsi, r10
	; Sys read code is 0, so i just clear register.
	xor eax, eax
	
	lea edx, [eax + 2]
	syscall

	; Check if failure while reading.
	cmp rax, 0
	; if lower or equal 0 I have error or end of file (wrong file structure).
	jle .failure_close

	; Read succeded, but it may have read only 1 byte.
	xor al, 1
	; Read equals 3 if it read 2 bytes, 0 otherwise.
	jnz .read_length_correct

	; Read read one byte only, update pointer, length parameter and repeat.
	dec dl
	inc rsi
	; I have al prepared by last xor.
	syscall

	cmp rax, 0
	; if lower or equal 0 I have error or end of file (wrong file structure).
	jle .failure_close
	dec rsi

.read_length_correct:
	
	; Read fragment and 4 byte of shift. 
	
	; In rdx there is 2, so I know that higher 48 bits are set 0, also in rsi, 
	; there is fragment_length from previous length it will fit in two bytes.
	movzx edx, word[rsi]
	; Move buffer address.
	mov rsi, r8
	; Save fragment length value for later.
	mov r12d, edx
	; Add extra 4 bits of shift.

	; Save initial read arguments (but only fragment length without extra 4).
	push rdx
	push rsi

	add edx, 4

.read_repeat:
	mov al, SYS_READ
	syscall
	; Previous xor left rax with 0 which is correct code.

	cmp rax, 0
	; if lower or equal 0 I have error or end of file (wrong file structure).
	jle .failure_close
	add rsi, rax
	sub edx, eax
	jnz .read_repeat

	jmp .ommit_failure
	; These jumps optimize section size, beacuse all jumps are short - 2 bytes.
.middle_failure_close:
	jmp .failure_close
.middle_failure:
	jmp .failure

.ommit_failure:

	; Calculate crc of current fragment.
	; Restore inital read arguments (rdx is reduced by 4 so it has only data length).
	pop rsi
	pop rdx
	; Now I have pointer to all read memory in rsi and its total length in rdx.
	
	xor eax, eax

.calculate_crc:

	; rax (eax because fits in 32 bits) stores current index+4, when it equals edx,
	; fragment length+4, I went through all fragment, and shift is next.
	cmp eax, edx
	je .calculations_finished

	; Set rcx to 0 - it will be used as index in byte_crc.
	xor ecx, ecx

	; Extract most important byte to r9b.
	rol r9, 8
	; Get value of that byte after combining with next fragment char.
	xor r9b, [rsi + rax]
	; Swap last byte - r9b becomes 0, as yet untouched rest. cl (rcx) becomes previous
	; most important byte of r9. I can acces byte_crc with it and perform correct xor.
	xchg r9b, cl
	xor r9, [r15 + rcx * 8]
	
	; Continue loop (at the begining check if out of range). Works with empty fragment.
	inc eax
	jmp .calculate_crc

	; It will be never visited, unless jumped to. It is used to make short jumps later.
.process_fragment_late:	
	jmp .process_fragment

.calculations_finished:
	; Fragment crc is processed, prepare for next fragment. Firstly check if fragment
	; points to itself.

	; rax stores correct index in buffer of shift - move to rax shift with sign extension.
	movsx rax, dword[rsi + rax] ; 32 bity
	
	; Copy from rax to rsi, it will be used in lseek.
	mov rsi, rax

	add rax, 6
	add rax, r12
	; Add 6 (length of buffer length and shift) and length of fragment. Check if its 0.
	; If it is then shift, points to same fragment.
	jz .process_fragment_done

	; Shift points to other fragment - perform lseek.	
	xor eax, eax
	mov al, SYS_LSEEK
	lea edx, [eax - SYS_LSEEK + SEEK_CUR]

	syscall

	; Check if lseek succeded - returns not error code.
	cmp rax, r13
	ja .middle_failure_close

	; Continue next fragment.
	jmp .process_fragment_late

.process_fragment_done:

	; Close file, there is 0 in rax (last shift)
	mov al, SYS_CLOSE
	syscall
	; Sys close should return 0, otherwise failure.
	cmp rax, r13
	ja .middle_failure

	; If previous jump didn't happen there is 0 in rax, set registers for 
	; SYS_WRITE - prepare for printing loop.
	mov al, SYS_WRITE
	lea edx, [eax - SYS_WRITE +1]
	lea edi, [eax - SYS_WRITE + STDOUT]

.continue_print:
	; If previous write succeded (or it is first), I have 1 in rax which is write code.
	mov rsi, r14

	; bt takes modulo 64, Only last byte is considered (bl).
	bt r9, rbx
	jb .write_0
	dec rsi
.write_0:
	syscall
	; SYS_WRITE wrote 0 or 1 char, or returned error value in range [-4095,-1]. I can 
	; just compare 32 bits with 1.
	cmp rax, r13
	ja .middle_failure

	; Decrease number of bit considered.
	dec bl
	; bh stored length of expected output - decrease not to write too much chars.
	dec bh
	jnz .continue_print
	
	; If last write succed, I have 1 in rax again.
	lea rsi, [r14 + 1]
	syscall
	; Check if write didn't return error.
	cmp rax, r13
	ja .middle_failure

	mov dil, 0
	mov al, SYS_EXIT
	syscall