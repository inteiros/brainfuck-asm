# Brainfuck Interpreter in x86-64 Assembly (NASM/Windows)

A complete Brainfuck interpreter written in pure x86-64 Assembly for Windows.

## Brainfuck Commands

| Command | Description |
|---------|-------------|
| `>`     | Move the data pointer to the right |
| `<`     | Move the data pointer to the left |
| `+`     | Increment the byte at the current position |
| `-`     | Decrement the byte at the current position |
| `.`     | Print the byte at the current position (ASCII) |
| `,`     | Read a byte of input and store it at the current position |
| `[`     | If the current byte is 0, jump to the matching `]` |
| `]`     | If the current byte is not 0, jump back to the matching `[` |

## Requirements

- **NASM** (Netwide Assembler) — [https://www.nasm.us/](https://www.nasm.us/)
- **GCC (MinGW)** — [https://www.mingw-w64.org/](https://www.mingw-w64.org/)

## Building

```bat
nasm -f win64 brainfuck.asm -o brainfuck.obj
gcc -nostdlib -o brainfuck.exe brainfuck.obj -lkernel32
```

or just

```bat
./build.bat
```

## Usage

```bat
brainfuck.exe <file.bf>
```

### Example
```bat
brainfuck.exe examples/msg.bf
```
Output: `made by @inteiros on github`

## Features

- 30,000-byte memory tape (standard Brainfuck)
- Tape bounds checking — prevents out-of-bounds memory access
- Bracket pre-processing for efficient execution (`[`/`]` matching map)
- Balanced bracket validation before execution
- Supports programs up to 64KB
- Maximum nested loop depth: 1,024
- Uses native Windows API (kernel32.dll)
- x86-64 with Windows x64 calling convention
