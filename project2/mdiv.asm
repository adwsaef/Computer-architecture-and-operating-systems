section .text
global mdiv

mdiv:
    ; I will store divider in r9.
    ; Pointer to dividend is in rdi.
    ; rsi - length of dividend is decresead, so last value is in [rdi + rsi*8].
    mov r9, rdx
    dec rsi

    ; If most important (sign) bit in dividend is on, set cl to 1, otherwise 0.
    or qword[rdi + rsi*8], 0
    sets cl

    ; Check sign in divider, if it is negative, change to positive in standard
    ; binary (it will fit) and set second bit in cl.
    or r9, 0
    jns .divider_sign_fix
    neg r9
    add cl, 2
.divider_sign_fix:
    
    ; Prepare for dividing loop: r8 will store current index (at the begining to
    ; most important number in dividend). div, divides rdx:rax, so I reset rdx.
    mov r8, rsi
    xor edx, edx

.divide_loop:
    ; Load current value from dividend.
    mov rax, [rdi + r8*8]
    ; If dividend is negative, flip bits. Information about it is stored in 
    ; least important bit in cl.
    test cl, 1
    jz .not_change_sign
    not rax
.not_change_sign:

    ; Previous rest is in rdx, current value is stored and fixed in rax, 
    ; perform division.
    div r9
    ; Quotient is in rax, so I save it in table, while rest in rdx will be used 
    ; in next division.
    mov [rdi + r8*8], rax

    ; Update index, if next index (r8) is non negative, continue loop.
    dec r8
    jns .divide_loop

    ; Last rest is in rdx, move it to rax, beacause it's result position.
    mov rax, rdx

    ; Now signs need to be fixed, if dividend was negative, by flipping bits, 
    ; I obtained result for (|d|-1)/|x| division, where d is dividend, and x divisor.

    ; If I flipped bits while dividing, I divided number smaller by one, 
    ; So increase rest if necessery (Possibly rest equals divider). 
    ; Also rest should be negative so i can do not operation (instead of neg and dec).
    test cl, 1
    jz .not_flip_rest
    not rax
.not_flip_rest:

    ; Reset next loop index position. Do it now, because CF flag will be important.
    xor r8d, r8d

    ; If -rest equals divider, fix rest to 0 and mark CF true (otherwise false).
    ; I will have to decrease quotient by one. Information about it will be stored 
    ; in CF. Add r9 and rax and check if it's zero.
    add r9, rax
    ; Clear CF.
    clc
    jnz .rest_not_equals_divider
    xor eax, eax
    ; Mark CF.
    stc
.rest_not_equals_divider:
    
    ; If exactly one of {divisor, dividend} is negative, quotient cannot be
    ; positive. It needs to be negated. Alternativly flip each bit, and 
    ; add one to whole table. If CF is on (for previous reason), then difference 
    ; reduces and only operation not needs to be done. So if 
    ; quotient can't be positive, I flip state of CF flag.
    ; Check parity of last byte of cl, without changing CF flag.
    inc cl
    dec cl
    jp .expected_positive
    ; Flip CF flag.
    cmc
.expected_positive:

.fix_quotient_loop:
    ; Flip bits if dividend shouldn't be positive.
    ; Check parity of number of bits in cl without changing CF flag.
    inc cl
    dec cl
    jp .quotient_not_change_sign
    not qword[rdi + r8*8]
.quotient_not_change_sign:

    ; Add CF. In total number represented in table is increased by one or zero.
    adc qword[rdi + r8*8], 0

    ; Continue loop if in range without modifying CF. Increase r8 to update 
    ; index. Decrease rsi to check how much left (use ZF flag).
    inc r8
    dec rsi 
    jns .fix_quotient_loop   

    ; Check if overflow. In such case dividend should be non negative but its 
    ; sign bit is on.
    ; Firstly check expected sign - it must be non negative.
    or cl, 0
    jnp .not_overflow

    ; Secondly, check sign bit, last loop left r8 with size of table.
    or qword[rdi + r8*8 - 8], 0
    jns .not_overflow

    ; Both conditions are true, overflow happened.
    ; In rdx there is last rest from division, it must have been division by -1, 
    ; thus rest was 0. I call division by it.
    div dl

.not_overflow:

    ret