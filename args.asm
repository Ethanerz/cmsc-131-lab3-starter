;
; args.asm - parse_args, the command line to a flag set, a pattern, and a
; file name. Callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it returns -1, which makes
; rengrep print its usage line for every command. Nothing else runs until
; this routine works, so write it first. It is the shortest of the four.
;
; The contract, from driver.c:
;
;       struct args *out            [ebp+16]
;       char **argv                 [ebp+12]
;       int argc                    [ebp+8]
;
;       int parse_args(int argc, char **argv, struct args *out)
;
;       struct args { int flags; char *pattern; char *path; };
;                     +0         +4             +8
;
;       FLAG_N = 1, FLAG_C = 2, FLAG_V = 4, FLAG_I = 8, FLAG_W = 16
;
; Fill out and return 0. Return -1 when the pattern or the file is missing,
; or when a third positional token appears. Return the offending character,
; as a positive number, on an unknown flag. The driver prints it.
;
; Requirements from the manual:
;
;   * A token whose first byte is '-' and whose second byte is not NUL is a
;     flag group, wherever it appears. -nvi is -n -v -i. "-" alone is not a
;     flag group.
;   * Every other token is positional. The first is the pattern, the second
;     is the file.
;   * Keep the flag characters in a table, in bit order, and find each one
;     with scasb. The bit is 1 shifted left by the table index. A chain of
;     cmp/je is the structure the rubric marks down.
;   * Set cld explicitly. scasb honours the direction flag.
;   * Preserve ebx, esi, edi, and ebp. Return in eax.
;   * No calls into the C standard library.
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _parse_args parse_args
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .data
flag_chars db 'n','c','v','i','w'

segment .text
        global  _parse_args

_parse_args:
        enter   0,0
        pusha
        cld
        mov     ebx, [ebp+16]
        xor     eax, eax
        mov     [ebx], eax
        mov     [ebx+4], eax
        mov     [ebx+8], eax
        mov     edx, 1

.token:
        cmp     edx, [ebp+8]        ; Use the full argc bound before reading argv[i].
        jge     .finish
        mov     esi, [ebp+12]
        mov     esi, [esi+edx*4]
        inc     edx
        cmp     byte [esi], '-'
        jne     .positional
        cmp     byte [esi+1], 0
        je      .positional
.flag:
        inc     esi
        movzx   eax, byte [esi]
        test    eax, eax
        jz      .token
        mov     edi, flag_chars
        mov     ecx, 5
        repne scasb
        jne     .return
        mov     eax, 4              ; scasb consumed the hit, so its index is 4 - ecx.
        sub     eax, ecx
        mov     ecx, eax
        mov     eax, 1
        shl     eax, cl
        or      [ebx], eax
        jmp     .flag

.positional:
        cmp     dword [ebx+4], 0
        jne     .path
        mov     [ebx+4], esi
        jmp     .token
.path:
        cmp     dword [ebx+8], 0
        jne     .invalid
        mov     [ebx+8], esi
        jmp     .token
.finish:
        cmp     dword [ebx+8], 0    ; A stored path implies a pattern was stored first.
        je      .invalid
        xor     eax, eax
        jmp     .return
.invalid:
        mov     eax, -1
.return:
        mov     [esp+28], eax
        popa
        leave
        ret
