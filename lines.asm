;
; lines.asm - index_lines, a file buffer to a list of lines. Callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it returns 0 lines, which makes
; rengrep print nothing. Your job is to replace that with the index
; described below.
;
; The contract, from driver.c:
;
;       int max                     [ebp+20]
;       struct line *out            [ebp+16]
;       int len                     [ebp+12]
;       char *buf                   [ebp+8]
;
;       struct line { int offset; int length; };
;
; Fill out with one entry per line and return the number of entries
; written. The capacity is a hard limit: stop when out is full and return
; what you wrote. max == 0 writes nothing and returns 0.
;
; Requirements from the manual:
;
;   * A line's length EXCLUDES its trailing newline.
;   * A file with no trailing newline still indexes its last line.
;   * An empty file (len == 0) has zero lines.
;   * Preserve ebx, esi, edi, and ebp. Return the count in eax.
;   * No calls into the C standard library.
;
; The manual calls this "buffer to line index". Walk the buffer, find the
; newlines yourself, and record where each line starts and how long it
; is. The driver reads the file into one buffer and uses your index to
; treat it as a list of lines.
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _index_lines index_lines
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _index_lines

_index_lines:
        enter   12,0
        pusha
        cld

        mov     eax, [ebp+12]
        mov     [ebp-12], eax       ; Total buffer length.
        mov     eax, [ebp+20]
        mov     [ebp-8], eax        ; Output capacity.
        mov     eax, [ebp+16]
        mov     [ebp-4], eax        ; Output array.
        mov     edi, [ebp+8]
        xor     ebx, ebx            ; Start offset of the current line.
        xor     edx, edx            ; Number of entries written.
        cmp     dword [ebp-8], 0
        jle     .done
        cmp     dword [ebp-12], 0
        jle     .done
        mov     ecx, [ebp+12]       ; Bytes remaining in the buffer.

.scan:
        test    ecx, ecx
        jz      .last
        mov     al, 10
        repne   scasb
        jnz     .last               ; No newline remains; consider an unterminated line.

        cmp     edx, [ebp-8]
        jge     .done
        mov     esi, [ebp-4]
        mov     [esi+edx*8], ebx
        mov     eax, [ebp-12]
        sub     eax, ecx
        dec     eax                 ; Newline offset.
        sub     eax, ebx
        mov     [esi+edx*8+4], eax
        inc     edx
        mov     eax, [ebp-12]
        sub     eax, ecx            ; Offset immediately after the newline.
        mov     ebx, eax
        jmp     .scan

.last:
        cmp     ebx, [ebp-12]
        jge     .done               ; Empty input or a trailing newline.
        cmp     edx, [ebp-8]
        jge     .done
        mov     esi, [ebp-4]
        mov     [esi+edx*8], ebx
        mov     eax, [ebp-12]
        sub     eax, ebx
        mov     [esi+edx*8+4], eax
        inc     edx

.done:
        mov     [esp+28], edx

        popa
        leave
        ret
