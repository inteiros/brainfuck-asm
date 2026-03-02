echo [1/2] assembling with NASM...
nasm -f win64 brainfuck.asm -o brainfuck.obj
if errorlevel 1 (
    echo assembly failed.
    exit /b 1
)


echo [2/2] linking with GCC...
gcc -nostdlib -o brainfuck.exe brainfuck.obj -lkernel32
if errorlevel 1 (
    echo linking failed.
    exit /b 1
)

echo build completed
echo usage: brainfuck.exe examples\msg.bf
