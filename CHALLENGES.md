# Challenges Faced & Solutions — Voting System Simulator

> Honest account of difficulties encountered during development, and how each was resolved.

---

## Challenge 1 — Managing the Limited Register File

### Problem

MIPS has only 32 registers. Complex procedures need to track multiple loop indices, array base addresses, computed values, and comparisons simultaneously. With `$t` registers being temporary (lost across calls) and only 8 `$s` registers available for long-lived values, register pressure is real.

**Symptom**: A loop counter stored in `$t0` was silently overwritten when a syscall clobbered `$a0`/`$v0`, causing an infinite loop.

### Root Cause

Syscalls (like `syscall 4` for print_string) use `$a0` and `$v0`. Any value in `$t` registers is caller-saved — meaning no one saves them for you. If a `$t` register holds a loop counter and a syscall is made inside the loop, the counter survives (syscalls don't typically destroy `$t` registers), but the bug hunt was confusing.

### Solution

Moved all persistent loop counters to `$s` registers (callee-saved):
```mips
# WRONG: $t0 is caller-saved — unpredictable across calls
li   $t0, 0            # loop counter
display_loop:
  # ... syscalls here might clobber $t0 in some situations ...
  addi $t0, $t0, 1

# CORRECT: $s0 is callee-saved — preserved across all calls
sw   $ra, 4($sp)       # must save $ra too since we call jal inside
sw   $s0, 0($sp)       # save $s0 at start of procedure
li   $s0, 0            # safe loop counter
display_loop:
  # ... syscalls, sub-calls — $s0 guaranteed preserved ...
  addi $s0, $s0, 1
lw   $s0, 0($sp)       # restore $s0 at end
```

**Lesson**: Always put loop counters and values that must survive `jal` calls into `$s` registers.

---

## Challenge 2 — Stack Corruption from Missing $ra Save

### Problem

The program crashed with an infinite loop or jumped to a random address when returning from `displayResults` inside `liveUpdate`.

**Symptom**: After `jal displayResults` inside `liveUpdate`, the program returned to the wrong place.

### Root Cause

`liveUpdate` uses `jal displayResults`. The `jal` instruction writes the return address into `$ra`. But `$ra` at that point held `liveUpdate`'s own return address (put there by `main`'s `jal liveUpdate`). After `jal displayResults`, `$ra` was overwritten with the address after the `jal displayResults` instruction — not the address for returning from `liveUpdate` to `main`.

When `displayResults` executed `jr $ra`, it went to the right place. But when `liveUpdate` then tried `jr $ra`, `$ra` now pointed into `liveUpdate`'s own code instead of back to `main` — creating an infinite loop.

### Solution

Save `$ra` on the stack at the start of ANY procedure that uses `jal`:

```mips
liveUpdate:
    addi $sp, $sp, -16
    sw   $ra, 12($sp)    # SAVE $ra FIRST — before any jal
    sw   $s0,  8($sp)
    sw   $s1,  4($sp)
    sw   $s2,  0($sp)

    # ... later ...
    jal  displayResults  # overwrites $ra with return addr for displayResults
    # ... displayResults returns here via its jr $ra ...

    # At end of liveUpdate:
    lw   $ra, 12($sp)    # RESTORE original $ra (pointing back to main)
    addi $sp, $sp, 16
    jr   $ra             # correctly returns to main
```

**Lesson**: The rule is simple — if your procedure calls any other procedure with `jal`, you MUST save `$ra`. This is non-negotiable.

---

## Challenge 3 — Array Byte Offset vs Element Index Confusion

### Problem

A vote was recorded at the wrong candidate's position. Debugging showed the wrong `vote_counts` address was being computed.

**Symptom**: Voting for Bob (index 1) incremented Carol's count (index 2).

### Root Cause

Initially wrote the offset calculation as:
```mips
add $t3, $t1, $s0    # WRONG: s0 is index (not byte offset)
lw  $t4, 0($t3)      # reads vote_counts + index, not vote_counts + index*4
```

MIPS memory is byte-addressable. Each `word` (int) is 4 bytes. Element at index `i` lives at address `base + i*4`, not `base + i`.

With index=1: `base + 1` reads a byte in the middle of Alice's word, not Bob's word.

### Solution

Always multiply index by 4 before adding to base address. Use `sll` (shift left logical by 2 = ×4):

```mips
sll $t2, $s0, 2       # t2 = index * 4  (shift left 2 = multiply by 4)
add $t3, $t1, $t2     # t3 = base + (index * 4) = correct address
lw  $t4, 0($t3)       # correctly loads the word at index i
```

Drew this memory diagram to make it visual:
```
vote_counts:
  base+0:  Alice  (index 0, offset 0*4=0)
  base+4:  Bob    (index 1, offset 1*4=4)
  base+8:  Carol  (index 2, offset 2*4=8)
  base+12: David  (index 3, offset 3*4=12)
  base+16: Eva    (index 4, offset 4*4=16)
```

**Lesson**: In MIPS array access, always: `offset = index × element_size`, where element_size = 4 for words.

---

## Challenge 4 — Pointer Array vs Value Array

### Problem

Trying to print a candidate name printed garbage characters or an address number instead of the name.

### Root Cause

`cand_names` is an array of **pointers** (addresses), not an array of characters. Loading from `cand_names[i]` gives an address — it does NOT give the string itself. The string is at THAT address.

Mistake:
```mips
la  $t1, cand_names
lw  $a0, 0($t1)       # a0 = 0x10010000 (address of "Alice...")
li  $v0, 1            # WRONG: print_int prints 0x10010000 as a number!
syscall
```

### Solution

Use `syscall 4` (print_string) after loading the pointer. `syscall 4` reads `$a0` as an address and prints the null-terminated string at that address:

```mips
la  $t1, cand_names
sll $t2, $s0, 2       # byte offset
add $t3, $t1, $t2
lw  $a0, 0($t3)       # load the POINTER VALUE (the address of the string)
li  $v0, 4            # CORRECT: print_string uses a0 as address to string
syscall               # prints "Alice Johnson" (or whichever candidate)
```

**Lesson**: `lw` from a pointer array gives you a pointer, not data. You need one more level of indirection — but in MIPS, syscall 4 performs that dereference automatically.

---

## Challenge 5 — Tie Detection Requiring Two Passes

### Problem

First attempted to detect ties in a single pass through `vote_counts`, tracking winners as we scanned. When finding a new max, we'd update the winner. But this meant we'd miss earlier candidates who tied at the same maximum.

**Symptom**: In a two-way tie between Alice and Carol, only Carol was reported (she was found last with the same max as Alice, overwriting Alice as winner).

### Root Cause

Single-pass logic:
```
i=0: Alice=3, max=3, winner=Alice
i=1: Bob=1, 1 < 3, skip
i=2: Carol=3, 3 >= 3 — skip if using ble (or overwrite if using blt)
```
With `ble` (skip if ≤): Alice is winner (correct only by chance).  
With `blt` (skip if <): Carol overwrites Alice as winner — wrong!

Neither approach correctly handles all tie scenarios in one pass.

### Solution

Two-phase algorithm:
- **Phase 1**: Find the maximum. This always requires exactly one full pass.
- **Phase 2**: Count (and list) candidates matching that maximum.

```mips
# Phase 2 is clean because we know the exact maximum value:
bne $t4, $s1, skip_this    # only match candidates with vote == max
addi $s3, $s3, 1           # increment tie_count
```

**Lesson**: Some problems genuinely require multiple passes. Forcing them into one pass creates correctness bugs that are hard to detect.

---

## Challenge 6 — Division by Zero in Statistics

### Problem

Selecting Statistics with zero total votes caused a MARS runtime error:
```
Error in mips/instructions/Arithmetic.java: Arithmetic overflow
```

### Root Cause

When computing the top candidate's vote share percentage:
```mips
div $t6, $t3    # t3 = total_votes = 0 → division by zero!
```

MIPS hardware generates an exception on integer division by zero. MARS reports this as a runtime error and halts.

### Solution

Guard every division by checking the denominator first:

```mips
beq $t3, $zero, stats_pct_zero    # if total == 0, skip division
li  $t5, 100
mul $t6, $s1, $t5                 # max * 100
div $t6, $t3                      # safe: t3 != 0
mflo $a0
li  $v0, 1
syscall
la  $a0, st_pct_post
li  $v0, 4
syscall
j   stats_pct_done

stats_pct_zero:
    li  $a0, 0
    li  $v0, 1
    syscall
    la  $a0, st_pct_post
    li  $v0, 4
    syscall
```

**Lesson**: In assembly, there is no automatic exception handling. You are responsible for every precondition. Always check denominators, array bounds, and null pointers manually.

---

## Challenge 7 — Debugging Infinite Loops from Wrong Branch Direction

### Problem

A loop continued forever, never reaching its exit condition.

**Symptom**: MARS appeared to hang; the Run button needed to be stopped manually.

### Root Cause

Used the wrong branch direction. Intended to exit when `i >= 5`:
```mips
blt $s0, 5, done_loop    # WRONG: exits when i < 5 (backwards!)
addi $s0, $s0, 1
j loop_start
```
This exits on the FIRST iteration (when i=0 < 5 is true), never runs the loop body.

Or the opposite: used `bge` when should have used `blt`:
```mips
bge $s0, 5, continue_loop  # exits when i >= 5 — skips the body!
j done_loop
```

### Solution

Use MARS single-step (F7) to trace branch decisions:
- Watch `$s0` increment
- Observe which branch is taken at each iteration
- Read the condition backwards if confused: `bge $s0, $t0, done` means "branch to done IF s0 >= t0"

Standard loop pattern used throughout:
```mips
li   $s0, 0             # i = 0 (initialization)
loop:
    lw   $t0, NUM_CANDS  # load limit (5)
    bge  $s0, $t0, done  # EXIT if i >= 5
    # ... loop body ...
    addi $s0, $s0, 1    # i++
    j    loop
done:
```

**Lesson**: Test loops with very small bounds first (1 or 2 iterations). Draw the loop logic on paper. Use MARS F7 single-step to trace actual branch behavior.

---

## Challenge 8 — Simulating MMIO Without Real Hardware

### Problem

The assignment required demonstrating Memory-Mapped I/O, but MARS's built-in MMIO (at `0xFFFF0000`) requires enabling the Keyboard and Display tool separately and works for keyboard/screen, not a voting terminal.

### Approach

Created custom `.data` variables that map conceptually to MMIO registers:

```
mmio_ctrl_reg  represents 0xFFFF0000 (Control Register)
mmio_data_reg  represents 0xFFFF0004 (Data Register)
mmio_stat_reg  represents 0xFFFF0008 (Status Register)
```

The `sw` instructions used to write to these variables are **identical** to what a real driver would use:

```mips
# Real hardware driver:      # Our simulation:
lui  $t0, 0xFFFF            la   $t1, mmio_ctrl_reg
li   $t1, 1                 li   $t0, 1
sw   $t1, 0($t0)            sw   $t0, 0($t1)
```

The console output explains each register write, making the MMIO concept clear even without real hardware.

**Lesson**: The concept (device control via memory writes) is what matters. The address value is just a hardware detail. The teaching value is preserved.

---

## Challenge 9 — Integer Average Truncation

### Problem

With `vote_counts = [1, 1, 1, 1, 1]` (5 votes total), the average showed `1` (correct).  
With `vote_counts = [3, 0, 0, 0, 0]` (3 votes, sum=3), average showed `0` — should be `0.6`.

### Root Cause

MIPS `div` does integer division. `3 / 5 = 0` (remainder 3). There are no floating-point operations in the `.text` segment without the MIPS FPU (co-processor 1).

### Accepted Behavior

Integer truncation is documented and acceptable for this project:
- Real-world voting statistics often use integer counts
- Fractional averages require co-processor 1 instructions (`add.s`, `div.s`) — beyond scope
- The percentage calculation partially compensates: `(max × 100) / total` gives integer percentage

For a future improvement: multiply the sum by 10 before dividing, then display as `X.Y`:
```mips
li   $t5, 10
mul  $t6, $s3, $t5      # sum * 10
div  $t6, $t0           # (sum * 10) / count
mflo $t1                # integer part of (average × 10)
# display as: "$t1 / 10 = X.Y"
```

**Lesson**: Know your instruction set. MIPS integer division truncates. Plan your arithmetic accordingly.

---

## Challenge 10 — Preventing Memory Corruption from Wrong Index After Reset

### Problem

After calling `resetElection`, subsequent voting sessions sometimes showed wrong candidates getting votes.

### Root Cause

`resetElection` correctly zeroed the data arrays but did NOT reset the `mmio_data_reg`. When `simulateTerminal` ran next, it read a stale value from the previous session and tried to use it — causing an off-by-one in vote recording.

### Solution

Added cleanup of ALL related variables in `resetElection`:

```mips
# Zero all MMIO registers too — not just vote_counts
la  $t0, mmio_ctrl_reg
sw  $zero, 0($t0)
la  $t0, mmio_data_reg
sw  $zero, 0($t0)
la  $t0, mmio_stat_reg
sw  $zero, 0($t0)
la  $t0, mmio_active_term
sw  $zero, 0($t0)
la  $t0, timer_counter
sw  $zero, 0($t0)
```

**Lesson**: "Reset" means reset EVERYTHING related to the election state — not just the obvious arrays. In embedded systems, incomplete resets are a frequent source of subtle bugs.

---

## Summary of Lessons Learned

| Lesson | Impact |
|---|---|
| Always save `$ra` before calling sub-procedures | Prevents return address corruption |
| Use `$s` registers for loop counters | Survives across syscalls and sub-calls |
| Array offset = index × 4, always use `sll x, 2` | Prevents reading wrong memory |
| Check denominators before every `div` | Prevents runtime exceptions |
| Test loops with small bounds and F7 step | Catches wrong branch direction |
| Two passes are sometimes necessary | Tie detection requires knowing maximum first |
| Reset ALL related state, not just arrays | Prevents stale-data bugs between sessions |
| Pointer arrays need two levels of access | `lw` gives address; syscall 4 dereferences it |
