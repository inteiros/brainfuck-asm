; brainfuck interpreter

default rel

%define TAPE_SIZE       30000
%define MAX_PROG_SIZE   65536
%define MAX_DEPTH       1024

section .data
    err_usage       db "usage: brainfuck.exe <file.bf>", 13, 10, 0
    err_usage_len   equ $ - err_usage

    err_open        db "error: could not open file.", 13, 10, 0
    err_open_len    equ $ - err_open

    err_read        db "error: failed to read file.", 13, 10, 0
    err_read_len    equ $ - err_read

    err_bracket     db "error: unmatched brackets.", 13, 10, 0
    err_bracket_len equ $ - err_bracket

    err_bounds      db "error: tape pointer out of bounds.", 13, 10, 0
    err_bounds_len  equ $ - err_bounds

section .bss
    tape            resb TAPE_SIZE          ; brainfuck memory tape
    tape_end:                               ; label marking end of tape
    program         resb MAX_PROG_SIZE      ; program buffer
    bracket_map     resd MAX_PROG_SIZE      ; bracket matching map [ ]
    bm_stack        resd MAX_DEPTH          ; stack for bracket matching
    prog_len        resd 1                  ; program length
    io_buf          resb 1                  ; I/O buffer (1 byte)
    bytes_rw        resd 1                  ; bytes read/written
    stdout_h        resq 1                  ; stdout handle
    stdin_h         resq 1                  ; stdin handle

section .text
    global main
    extern __imp_GetStdHandle
    extern __imp_WriteConsoleA
    extern __imp_ReadConsoleA
    extern __imp_GetCommandLineA
    extern __imp_CreateFileA
    extern __imp_ReadFile
    extern __imp_CloseHandle
    extern __imp_ExitProcess

main:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    rsi
    push    rdi
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 104                ; local space + alignment (must be 16-aligned)

    call    [__imp_GetCommandLineA]
    mov     rsi, rax

    ; Skip the executable name
    cmp     byte [rsi], '"'
    jne     .skip_no_quote

    inc     rsi
.find_end_quote:
    cmp     byte [rsi], 0
    je      .no_args
    cmp     byte [rsi], '"'
    je      .found_end_quote
    inc     rsi
    jmp     .find_end_quote
.found_end_quote:
    inc     rsi
    jmp     .skip_spaces

.skip_no_quote:
.skip_exe_name:
    cmp     byte [rsi], 0
    je      .no_args
    cmp     byte [rsi], ' '
    je      .skip_spaces
    cmp     byte [rsi], 9
    je      .skip_spaces
    inc     rsi
    jmp     .skip_exe_name

.skip_spaces:
    cmp     byte [rsi], ' '
    je      .skip_sp
    cmp     byte [rsi], 9
    je      .skip_sp
    jmp     .got_filename
.skip_sp:
    inc     rsi
    jmp     .skip_spaces

.got_filename:
    cmp     byte [rsi], 0
    je      .no_args

    ; RSI now points to the filename
    ; remove quotes if present
    cmp     byte [rsi], '"'
    jne     .filename_ready
    inc     rsi
    mov     rdi, rsi
.find_closing_quote:
    cmp     byte [rdi], 0
    je      .filename_ready
    cmp     byte [rdi], '"'
    je      .remove_quote
    inc     rdi
    jmp     .find_closing_quote
.remove_quote:
    mov     byte [rdi], 0
.filename_ready:
    mov     r12, rsi                ; R12 = saved filename pointer

    ; CreateFileA(lpFileName, dwDesiredAccess, dwShareMode,
    ;             lpSecurityAttributes, dwCreationDisposition,
    ;             dwFlagsAndAttributes, hTemplateFile)
    mov     qword [rsp+48], 0      ; arg7: hTemplateFile = NULL
    mov     dword [rsp+40], 0x80   ; arg6: FILE_ATTRIBUTE_NORMAL
    mov     dword [rsp+32], 3      ; arg5: OPEN_EXISTING
    xor     r9d, r9d               ; arg4: lpSecurityAttributes = NULL
    mov     r8d, 1                 ; arg3: FILE_SHARE_READ
    mov     edx, 0x80000000        ; arg2: GENERIC_READ
    mov     rcx, r12               ; arg1: lpFileName
    call    [__imp_CreateFileA]
    cmp     rax, -1
    je      .err_open
    mov     rbx, rax               ; RBX = file handle

    ; ReadFile(hFile, lpBuffer, nNumberOfBytesToRead, lpNumberOfBytesRead, lpOverlapped)
    mov     qword [rsp+32], 0      ; arg5: lpOverlapped = NULL
    lea     r9, [bytes_rw]         ; arg4: lpNumberOfBytesRead
    mov     r8d, MAX_PROG_SIZE - 1 ; arg3: nNumberOfBytesToRead
    lea     rdx, [program]         ; arg2: lpBuffer
    mov     rcx, rbx               ; arg1: hFile
    call    [__imp_ReadFile]
    test    eax, eax
    jz      .err_read

    ; program size read
    mov     eax, [bytes_rw]
    mov     [prog_len], eax
    lea     rcx, [program]
    mov     byte [rcx + rax], 0    ; null-terminate

    ; close the file
    mov     rcx, rbx
    call    [__imp_CloseHandle]

    ; re-process
    call    build_bracket_map
    test    eax, eax
    jnz     .err_bracket

    ; get stdout and stdin handles
    mov     ecx, -11               ; STD_OUTPUT_HANDLE
    call    [__imp_GetStdHandle]
    mov     [stdout_h], rax

    mov     ecx, -10               ; STD_INPUT_HANDLE
    call    [__imp_GetStdHandle]
    mov     [stdin_h], rax

    lea     rdi, [tape]
    mov     ecx, TAPE_SIZE
    xor     eax, eax
    rep     stosb

    ; execute
    ; R13D = instruction pointer (index into program)
    ; R14  = tape pointer (absolute address)
    ; R15  = program base address
    xor     r13d, r13d
    lea     r14, [tape]
    lea     r15, [program]

.exec_loop:
    cmp     r13d, [prog_len]
    jge     .done

    movzx   eax, byte [r15 + r13]

    cmp     al, '>'
    je      .cmd_right
    cmp     al, '<'
    je      .cmd_left
    cmp     al, '+'
    je      .cmd_inc
    cmp     al, '-'
    je      .cmd_dec
    cmp     al, '.'
    je      .cmd_out
    cmp     al, ','
    je      .cmd_in
    cmp     al, '['
    je      .cmd_loop_start
    cmp     al, ']'
    je      .cmd_loop_end

    ; ignore the other stuff
    inc     r13d
    jmp     .exec_loop

; move pointer right 
.cmd_right:
    lea     rax, [r14 + 1]
    lea     rcx, [tape_end]
    cmp     rax, rcx
    jge     .err_bounds
    inc     r14
    inc     r13d
    jmp     .exec_loop

; move pointer left
.cmd_left:
    lea     rax, [r14 - 1]
    lea     rcx, [tape]
    cmp     rax, rcx
    jl      .err_bounds
    dec     r14
    inc     r13d
    jmp     .exec_loop

; increment cell
.cmd_inc:
    inc     byte [r14]
    inc     r13d
    jmp     .exec_loop

; decrement cell
.cmd_dec:
    dec     byte [r14]
    inc     r13d
    jmp     .exec_loop

; print cell
.cmd_out:
    mov     al, [r14]
    mov     [io_buf], al

    ; WriteConsoleA(hStdOut, &io_buf, 1, &bytes_rw, NULL)
    mov     qword [rsp+32], 0      ; lpReserved = NULL
    lea     r9, [bytes_rw]         ; lpNumberOfCharsWritten
    mov     r8d, 1                 ; nNumberOfCharsToWrite
    lea     rdx, [io_buf]          ; lpBuffer
    mov     rcx, [stdout_h]        ; hConsoleOutput
    call    [__imp_WriteConsoleA]

    inc     r13d
    jmp     .exec_loop

; read a character
.cmd_in:
    ; ReadConsoleA(hStdIn, &io_buf, 1, &bytes_rw, NULL)
    mov     qword [rsp+32], 0      ; pInputControl = NULL
    lea     r9, [bytes_rw]         ; lpNumberOfCharsRead
    mov     r8d, 1                 ; nNumberOfCharsToRead
    lea     rdx, [io_buf]          ; lpBuffer
    mov     rcx, [stdin_h]         ; hConsoleInput
    call    [__imp_ReadConsoleA]

    mov     al, [io_buf]
    mov     [r14], al
    inc     r13d
    jmp     .exec_loop

.cmd_loop_start:
    cmp     byte [r14], 0
    jne     .loop_start_continue
    ; cell is 0, jump to matching ]
    lea     rax, [bracket_map]
    mov     r13d, [rax + r13 * 4]
    inc     r13d
    jmp     .exec_loop
.loop_start_continue:
    inc     r13d
    jmp     .exec_loop

.cmd_loop_end:
    cmp     byte [r14], 0
    je      .loop_end_continue
    ; cell is not 0, jump back to matching [
    lea     rax, [bracket_map]
    mov     r13d, [rax + r13 * 4]
    inc     r13d
    jmp     .exec_loop
.loop_end_continue:
    inc     r13d
    jmp     .exec_loop

.done:
    xor     ecx, ecx               ; exit code 0
    call    [__imp_ExitProcess]

; error handling
.no_args:
    lea     rdx, [err_usage]
    mov     r8d, err_usage_len
    jmp     .print_error_and_exit

.err_open:
    lea     rdx, [err_open]
    mov     r8d, err_open_len
    jmp     .print_error_and_exit

.err_read:
    mov     rcx, rbx
    call    [__imp_CloseHandle]
    lea     rdx, [err_read]
    mov     r8d, err_read_len
    jmp     .print_error_and_exit

.err_bracket:
    lea     rdx, [err_bracket]
    mov     r8d, err_bracket_len
    jmp     .print_error_and_exit

.err_bounds:
    lea     rdx, [err_bounds]
    mov     r8d, err_bounds_len
    jmp     .print_error_and_exit

; common error printer: RDX = message, R8D = length
.print_error_and_exit:
    mov     r12, rdx                ; save message pointer
    mov     r13d, r8d               ; save message length

    mov     ecx, -11               ; STD_OUTPUT_HANDLE
    call    [__imp_GetStdHandle]

    ; WriteConsoleA(hStdOut, msg, len, &bytes_rw, NULL)
    mov     qword [rsp+32], 0
    lea     r9, [bytes_rw]
    mov     r8d, r13d
    mov     rdx, r12
    mov     rcx, rax
    call    [__imp_WriteConsoleA]

    mov     ecx, 1                 ; exit code 1
    call    [__imp_ExitProcess]

; builds the matching map for [ and ]
; returns 0 in EAX on success, 1 on error (unmatched brackets)
build_bracket_map:
    push    rbx
    push    rsi
    push    rdi
    sub     rsp, 32                 ; shadow space + alignment

    xor     esi, esi                ; index in program
    xor     edi, edi                ; stack top pointer

.bm_loop:
    cmp     esi, [prog_len]
    jge     .bm_done

    lea     rax, [program]
    movzx   eax, byte [rax + rsi]

    cmp     al, '['
    je      .bm_open
    cmp     al, ']'
    je      .bm_close

    inc     esi
    jmp     .bm_loop

.bm_open:
    ; push position onto stack
    cmp     edi, MAX_DEPTH
    jge     .bm_error
    lea     rax, [bm_stack]
    mov     [rax + rdi * 4], esi
    inc     edi
    inc     esi
    jmp     .bm_loop

.bm_close:
    ; pop from stack
    test    edi, edi
    jz      .bm_error
    dec     edi
    lea     rax, [bm_stack]
    mov     ebx, [rax + rdi * 4]   ; EBX = position of matching [

    ; map [ -> ] and ] -> [
    lea     rax, [bracket_map]
    mov     [rax + rbx * 4], esi
    mov     [rax + rsi * 4], ebx

    inc     esi
    jmp     .bm_loop

.bm_done:
    test    edi, edi
    jnz     .bm_error

    xor     eax, eax                ; return 0 (success)
    jmp     .bm_ret

.bm_error:
    mov     eax, 1                  ; return 1 (error)

.bm_ret:
    add     rsp, 32
    pop     rdi
    pop     rsi
    pop     rbx
    ret
