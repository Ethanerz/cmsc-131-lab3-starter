;
; match.asm - line_matches, substring search with case folding and word
; boundaries. Callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it always returns 0 (no
; match), which makes rengrep print nothing. Your job is to replace that
; with the search described below.
;
; The contract, from driver.c:
;
;       int line_matches(char *line, int linelen,
;                        char *pat, int patlen,
;                        int fold, int whole)
;
; so on the stack after a cdecl call:
;       [ebp+8]  = line
;       [ebp+12] = linelen
;       [ebp+16] = pat
;       [ebp+20] = patlen
;       [ebp+24] = fold
;       [ebp+28] = whole
;
; Return 1 in eax if pat occurs in line, 0 otherwise.
;
; Requirements from the manual:
;
;   * Use the x86 string instructions for the inner comparison. repe cmpsb
;     at minimum. A mov/cmp loop does not satisfy the activity.
;   * fold: compare case-insensitively WITHOUT modifying the buffer. Fold
;     in a register at comparison time. This path cannot use repe cmpsb
;     (it compares raw bytes), so a folding loop for that path is expected.
;   * whole: a match counts only when the byte before the match and the
;     byte after it are both non-word characters or absent. A failed
;     word-boundary check does NOT end the search. Keep scanning.
;   * The search bound is linelen - patlen, not linelen. Compare it with a
;     signed jump. When patlen is larger than linelen the difference is
;     negative. An unsigned jump reads it as enormous, and the scan runs
;     off the line into memory the process does not own and faults. This
;     is the Block 5 lesson.
;   * An empty pattern matches at every position, as it does in grep. A
;     rep prefix with ecx = 0 executes nothing and leaves the flags as they
;     were, so set ZF yourself before repe cmpsb. A bottom-tested folding
;     loop needs its own guard.
;   * Set cld explicitly. The direction flag persists across calls and
;     assuming it is clear is how a routine that works alone breaks when
;     called after something else.
;   * Preserve ebx, esi, edi, and ebp. Return in eax.
;   * No calls into the C standard library.
;
; Word characters are A-Z, a-z, 0-9, and _.
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _line_matches line_matches
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _line_matches

_line_matches:
        enter   0,0
        pusha

        cld

        ; Loop bound: start = 0 to linelen - patlen (signed)
        mov     edx, [ebp+12]   ; linelen
        sub     edx, [ebp+20]   ; edx = linelen - patlen
        xor     ebx, ebx        ; start = 0

        mov     eax, [ebp+24]   ; fold
        test    eax, eax
        jnz     .fold_loop

        ; Fast path (fold == 0)
.fast_loop:
        cmp     ebx, edx
        jg      .not_found

        mov     esi, [ebp+8]    ; line
        add     esi, ebx        ; line + start
        mov     edi, [ebp+16]   ; pat
        mov     ecx, [ebp+20]   ; patlen
        test    ecx, ecx        ; set ZF=1 when patlen == 0 before repe cmpsb
        repe    cmpsb
        jne     .fast_next

        call    .check_whole
        test    eax, eax
        jnz     .found

.fast_next:
        inc     ebx
        jmp     .fast_loop

        ; Folding path (fold != 0)
.fold_loop:
        cmp     ebx, edx
        jg      .not_found

        mov     ecx, [ebp+20]   ; patlen
        test    ecx, ecx        ; guard for patlen == 0
        jz      .fold_matched

        mov     esi, [ebp+8]    ; line
        add     esi, ebx        ; line + start
        mov     edi, [ebp+16]   ; pat

.fold_cmp:
        lodsb                   ; al = *esi++
        cmp     al, 'A'
        jb      .fold_p
        cmp     al, 'Z'
        ja      .fold_p
        add     al, 32          ; fold A-Z -> a-z in register

.fold_p:
        mov     ah, al
        mov     al, [edi]
        inc     edi
        cmp     al, 'A'
        jb      .fold_eq
        cmp     al, 'Z'
        ja      .fold_eq
        add     al, 32          ; fold A-Z -> a-z in register

.fold_eq:
        cmp     ah, al
        jne     .fold_next
        dec     ecx
        jnz     .fold_cmp

.fold_matched:
        call    .check_whole
        test    eax, eax
        jnz     .found

.fold_next:
        inc     ebx
        jmp     .fold_loop

; Check word boundaries for match at offset ebx (length [ebp+20]).
; Returns eax = 1 if whole == 0 or both boundaries are non-word/absent, 0 otherwise.
; Preserves ebx and edx.
.check_whole:
        mov     eax, [ebp+28]   ; whole
        test    eax, eax
        jz      .whole_ok

        test    ebx, ebx
        jz      .check_after
        mov     esi, [ebp+8]
        mov     al, [esi + ebx - 1]
        call    .is_word
        test    eax, eax
        jnz     .whole_fail

.check_after:
        cmp     ebx, edx
        je      .whole_ok
        mov     esi, [ebp+8]
        add     esi, ebx
        add     esi, [ebp+20]
        mov     al, [esi]
        call    .is_word
        test    eax, eax
        jnz     .whole_fail

.whole_ok:
        mov     eax, 1
        ret

.whole_fail:
        xor     eax, eax
        ret

; Input: al = byte to test
; Output: eax = 1 if word char (A-Z, a-z, 0-9, _), 0 otherwise
.is_word:
        cmp     al, '_'
        je      .is_word_yes
        cmp     al, '0'
        jb      .is_word_no
        cmp     al, '9'
        jbe     .is_word_yes
        cmp     al, 'A'
        jb      .is_word_no
        cmp     al, 'Z'
        jbe     .is_word_yes
        cmp     al, 'a'
        jb      .is_word_no
        cmp     al, 'z'
        jbe     .is_word_yes
.is_word_no:
        xor     eax, eax
        ret
.is_word_yes:
        mov     eax, 1
        ret

.found:
        popa
        mov     eax, 1
        leave
        ret

.not_found:
        popa
        mov     eax, 0
        leave
        ret
