<!--no-pdf-->
# CMSC 131 Lab 3 Starter

[![lab3-checks](https://github.com/WhiteLicorice/cmsc-131-lab3-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab3-starter/actions/workflows/test.yml)

A grep clone whose correctness is agreement with `grep` itself, byte for byte. The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile            platform preamble and build rules
driver.c            provided: file reading, the line loop, and output
cdecl.h             provided: the cdecl macros for the C boundary
args.asm            yours
match.asm           yours
lines.asm           yours
fmt.asm             yours
run_tests.sh        provided: the correctness gate
contract_test.c     provided: the second pass, in C
contract_regs.asm   provided: register checks for contract_test
LICENSE             provided: the repository licence
tests/              provided: the test corpus
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use
your terminal.

```bash
make
make check
```

`make` builds `rengrep` and `contract_test`. `make check` builds both, then
runs `./run_tests.sh`, which reports each test and exits nonzero when any
of them differ.

The first `make check` takes the longest, often more than a minute on
Windows. It saves the output of your installed `grep` in `.grep-cache`, and
later runs read that saved output. A change to your `grep`, `run_tests.sh`,
or a test file makes the next run save the output again.

The gate has two passes. The first runs your tool and `grep` with the same
arguments and compares the two outputs byte for byte. It does that across
all 32 flag subsets, 7 patterns, and 6 files: 1344 comparisons. The second
is `contract_test`. It calls the four routines directly. It checks the
capacity argument, the boundary rules, the formatter, the parser, and the
register discipline. Both passes run every time, because each one catches
what the other cannot.

## Validation Status

The completed implementation passes all 1569 checks on `main`: 1568
byte-for-byte comparisons against `grep` and the `contract_test` pass. The
argument parsing, line indexing, matching, formatting, and added edge-case
coverage are merged. The provided files remain unchanged from the starter.

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `driver.c`, `Makefile`, `run_tests.sh`, or a `tests/`
file appears as a diff in the open.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

---

## Design Notes

Complete this section before the Week 1 progress report. The syllabus asks
for problem analysis, a solution architecture, and an estimated timeline.
Keep each part short. Update it when the plan changes.

### Problem analysis

The flags select numbered output (`-n`), matching-line counts (`-c`),
inverted selection (`-v`), case-insensitive matching (`-i`), and whole-word
matching (`-w`). The installed `grep` is the oracle: for each tested
invocation, `rengrep` must produce the same output bytes. In particular,
`-w` does not select a substring inside a longer word; the bytes on both
sides of a match must be absent or non-word characters.

**Matching (`match.asm`, Ethan):** `line_matches` implements `-i` (`fold != 0`, ASCII case-insensitive matching) and `-w` (`whole != 0`, whole-word matching, where word characters are `A-Z`, `a-z`, `0-9`, and `_`). Agreement with `grep` requires that a substring match inside a longer word (e.g., `cat` inside `concatenate` under `-w cat`) does not count, and that a failed word-boundary check keeps scanning for a later whole-word match on the same line. An empty pattern (`patlen == 0`) matches at every position under normal search, and under `-w` matches only at positions bounded by non-word characters or line ends (such as an empty line or adjacent to whitespace/punctuation).

### Solution architecture

The driver reads the file into one byte buffer. `index_lines` scans that
buffer for newline bytes and stores each line's starting offset and length
without the newline; it also records a final unterminated line. The driver
passes slices of this buffer to `line_matches`, which searches for the
pattern, optionally folding case or checking whole-word boundaries.
`parse_args` walks grouped flag characters against a table in `n`, `c`,
`v`, `i`, `w` bit order and stores the pattern and path. `int_to_dec`
converts output numbers by collecting decimal remainders on the stack and
emitting them in reverse order.

Each assembly routine follows the cdecl interface, clears the direction
flag before using string instructions, preserves `ebx`, `esi`, and `edi`,
and returns its result in `eax`. `ebp` is maintained as the frame pointer.

**Matching (`match.asm`, Ethan):**
- **Bounds and direction:** `_line_matches` clears `DF` with `cld`, computes `edx = linelen - patlen`, and loops `ebx` (`start`) from `0` to `edx` with a signed comparison (`jg`), so `patlen > linelen` exits immediately without reading past the line.
- **Fast path (`fold == 0`):** Sets `esi = line + start`, `edi = pat`, `ecx = patlen`, and runs `test ecx, ecx` before `repe cmpsb` so an empty pattern sets `ZF = 1` and matches.
- **Folding path (`fold != 0`):** Uses a byte-by-byte loop (`lodsb` / `[edi]`) with an explicit `ecx == 0` guard, folding only ASCII `A-Z` to `a-z` in registers (`al`/`ah`) so non-letters like `[` and `{` are not conflated.
- **Whole-word check (`whole != 0`):** Both paths call `.check_whole` (and `.is_word`), which checks that `start == 0` or `line[start - 1]` is non-word, and `start == linelen - patlen` or `line[start + patlen]` is non-word. If a boundary fails, the loop increments `ebx` and continues scanning.
- **Registers:** `pusha`/`popa` preserves `ebx`, `esi`, `edi`, and `ebp`, returning `1` or `0` in `eax`. Inside the routine, `ebx` holds `start`, `edx` holds `linelen - patlen`, `esi`/`edi`/`ecx` drive the comparison, and `eax` holds flags, folded bytes, and helper return values.
- **Why not write the folded text back into the buffer?** `driver.c` prints matched lines directly from the same input buffer, so modifying it in place would lowercase the output and break byte-for-byte agreement with `grep`. In addition, `line` or `pat` may live in read-only memory (such as string literals in `contract_test.c`), where a write would fault, and `contract_test` explicitly checks that `line_matches` leaves the buffer unchanged.

### Timeline

Target milestones by week; the merge order prioritizes the parser and line
index so the first grep comparisons can run.

| Week | Goal | Owner |
|---|---|---|
| 1 | Land argument parsing and line indexing; complete design notes | Lunele, Marc |
| 2 | Complete matching, formatting, and the edge-case corpus | Ethan, Lunele |
| 3 | Run the full gate and record observed quirks and issues | Whole group |
| 4 | Defense | Whole group |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem | Owner |
|---|---|
| Buffering and lines (`lines.asm`) | Marc |
| Matching (`match.asm`) | Ethan |
| Formatting and flags (`fmt.asm`, `args.asm`, the tests you add) | Lunele |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- None found: all 1569 checks pass on `main`.

### Quirks

- GNU grep prints no output for `-c -v` with an empty pattern, even though
  the selected-line count is zero. With `-w`, the empty pattern can match a
  blank line: `grep -w ''` selects it. Therefore, `-c -v -w ''` counts lines
  according to whether the empty pattern has a valid whole-word boundary;
  it does not simply treat every line as unmatched. The driver handles the
  no-`-w` empty-pattern count exception explicitly to preserve byte-for-byte
  agreement.
