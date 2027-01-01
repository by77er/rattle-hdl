/* Enough of riscv-tests' own environment for this core, which has no CSRs, no traps and no fences, so that the
   official tests can run on it unchanged. A test says how it went by storing 1, which is passed, or 2, which is
   failed, at the last word of the memory, and leaves the number of the check that failed in x3. Nothing is copied
   from riscv-tests: `tests/riscv.sh` fetches the tests and builds them against this file. */

#ifndef _ENV_RATTLE_H
#define _ENV_RATTLE_H

/* Which register holds the number of the check being run, and the byte address of the word the core answers in:
   the last word of a memory of 2^12 words, which is what examples/tests builds. */
#define TESTNUM gp
#define OUT 16380

#define RVTEST_RV32U
#define RVTEST_RV64U
#define RVTEST_RV32M
#define RVTEST_RV64M

#define RVTEST_CODE_BEGIN \
        .section .text.init; \
        .globl _start; \
_start:

#define RVTEST_CODE_END

#define RVTEST_SAY(answer) \
        li t5, OUT; \
        li t6, answer; \
        sw t6, 0(t5); \
9:      j 9b

#define RVTEST_PASS RVTEST_SAY(1)
#define RVTEST_FAIL RVTEST_SAY(2)

#define RVTEST_DATA_BEGIN .align 4; .global begin_signature; begin_signature:
#define RVTEST_DATA_END .align 4; .global end_signature; end_signature:

#endif
