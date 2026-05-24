# Technical Explanation — Voting System Simulator

> Deep-dive into every module's implementation, algorithms, and design decisions.

---

## 1. Project Architecture

The program follows a **dispatch-loop architecture**: `main` calls `displayMenu` to get a choice, then branches via `beq` to the correct module. Each module is a self-contained procedure that saves and restores all registers it uses.

```
main()
  └── loop:
        jal displayMenu  -> returns choice in $v0
        beq $v0, 1 -> castVote()
        beq $v0, 2 -> displayResults()
        beq $v0, 3 -> calculateStatistics()
        beq $v0, 4 -> findWinner()
        beq $v0, 5 -> resetElection()
        beq $v0, 6 -> simulateTerminal()
        beq $v0, 7 -> liveUpdate()
        beq $v0, 0 -> exit
```

---

## 2. Data Segment Layout

### 2.1 Candidate Names — Two-Level Indirection

Candidate names are stored as two separate layers:

**Layer 1 — Strings** (in `.data`):
```
cand1_name: .asciiz "Alice Johnson"   <- 14 bytes (13 chars + 1 null)
cand2_name: .asciiz "Bob Smith"       <- 10 bytes
...
```

**Layer 2 — Pointer Array** (in `.data`):
```
cand_names: .word cand1_name, cand2_name, cand3_name, cand4_name, cand5_name
```

`cand_names` does NOT store the strings. It stores the **memory addresses** of the strings. This is a pointer array — exactly like `char* names[]` in C.

To print name at index `i`:
```mips
la  $t1, cand_names       # $t1 = address of pointer array
sll $t2, $i, 2           # $t2 = i * 4 (each pointer = 4 bytes)
add $t3, $t1, $t2        # $t3 = address of pointer cand_names[i]
lw  $a0, 0($t3)          # $a0 = value of pointer (= address of string)
li  $v0, 4
syscall                   # print_string reads from address in $a0
```

### 2.2 Vote Counts Array

`vote_counts` is a flat array of 5 integers (words), each 4 bytes:

```
vote_counts + 0:  votes for Alice  (4 bytes, initially 0)
vote_counts + 4:  votes for Bob    (4 bytes, initially 0)
vote_counts + 8:  votes for Carol  (4 bytes, initially 0)
vote_counts + 12: votes for David  (4 bytes, initially 0)
vote_counts + 16: votes for Eva    (4 bytes, initially 0)
```

---

## 3. Module: castVote

### Algorithm
1. Display all 5 candidates in a numbered list (loop i = 0..4)
2. Read integer input from user
3. Validate: `1 ≤ input ≤ 5`
4. Convert: `index = input - 1` (from 1-based to 0-based)
5. Increment `vote_counts[index]` and `total_votes`

### Array Write Pattern

```mips
la   $t1, vote_counts       # load base address of array
sll  $t2, $s0, 2           # byte offset = index * 4
add  $t3, $t1, $t2         # effective address = base + offset
lw   $t4, 0($t3)           # load current vote count from memory
addi $t4, $t4, 1           # increment by 1
sw   $t4, 0($t3)           # store updated count back to memory
```

**Why `sll $t2, $s0, 2`?** Shifting left by 2 = multiply by 4. MIPS words are 4 bytes, so element `i` lives at `base + i*4`. The shift avoids a `mul` instruction.

### Validation

MIPS does not throw exceptions for out-of-bounds access. Manual bounds check:
```mips
blt $t0, 1, invalid    # branch if input < 1
bgt $t0, 5, invalid    # branch if input > 5
```

---

## 4. Module: displayResults

### Algorithm
Loop `i = 0..4`, for each candidate: print name, vote count, and '#' bar chart (inner loop).

### Nested Loops in MIPS

```mips
li $s0, 0                       # outer: i = 0
outer_loop:
  bge $s0, 5, outer_done        # exit outer when i >= 5
  lw $t4, vote_counts[i]        # load vote count
  li $t5, 0                     # inner: j = 0
  inner_loop:
    bge $t5, $t4, inner_done    # exit inner when j >= count
    # print '#'
    addi $t5, $t5, 1            # j++
    j inner_loop
  inner_done:
  addi $s0, $s0, 1              # i++
  j outer_loop
outer_done:
```

---

## 5. Module: calculateStatistics — Deep Dive

### Single-Pass O(n) Algorithm

**Naive**: 3 loops = 3N reads. **Ours**: 1 loop = N reads.

```
Initialize (seed with vote_counts[0]):
  max     = vote_counts[0]
  min     = vote_counts[0]
  sum     = vote_counts[0]
  top_idx = 0

For i = 1 to 4:
  current = vote_counts[i]
  if current > max:  max = current; top_idx = i
  if current < min:  min = current
  sum += current

average = sum / 5   (integer division)
```

### Integer Division with `div`

MIPS division stores results in two special registers (HI and LO):
```mips
div $s3, $t0    # divides: $s3 / $t0
                # LO = quotient; HI = remainder
mflo $t1        # "move from LO" -> get quotient (the average)
mfhi $t0        # "move from HI" -> get remainder (for modulo checks)
```

---

## 6. Module: findWinner — Deep Dive

### Two-Phase Algorithm

**Phase 1** — Find maximum (one scan):
```
max = vote_counts[0]; winner_idx = 0
for i = 1..4:
  if vote_counts[i] > max: max = vote_counts[i]; winner_idx = i
```

**Phase 2** — Count candidates at maximum (tie detection):
```
tie_count = 0
for i = 0..4:
  if vote_counts[i] == max: tie_count++
```

**Decision**:
- `tie_count == 1`: single winner → display winner
- `tie_count  > 1`: tie → list all tied candidates

Why two passes? We cannot know there is a tie until we know the maximum. This is the classic two-scan pattern.

---

## 7. Module: resetElection — Deep Dive

### The Array-Zeroing Loop

This is the assembly equivalent of `memset(vote_counts, 0, 20)`:

```mips
li  $s0, 0                  # i = 0
la  $t0, vote_counts        # base address of vote array

rst_loop:
  bge $s0, 5, done          # exit when i >= 5

  sll $t1, $s0, 2           # byte offset = i * 4
  add $t2, $t0, $t1         # effective address = base + offset
  sw  $zero, 0($t2)         # vote_counts[i] = 0  <-- KEY OPERATION

  addi $s0, $s0, 1          # i++
  j rst_loop
```

**`sw $zero, 0($t2)`**: `$zero` is the MIPS zero register — always reads as 0. This writes 4 zero bytes to the computed address. This single instruction is the hardware-level "clear memory" operation.

### Why Explicit Zeroing Matters

- C: `memset()` does this for you
- Assembly: YOU are implementing `memset()`
- Embedded firmware: RAM is NOT zeroed on startup — you must do it
- Historical bugs from not zeroing: stale vote data, security vulnerabilities

---

## 8. Module: simulateTerminal — MMIO Deep Dive

### What is MMIO?

Memory-Mapped I/O maps device registers to memory addresses. Software uses `lw`/`sw` instructions — no special I/O instructions needed.

Real MARS MMIO (keyboard/display, enable via Tools menu):
```
0xFFFF0000  Receiver Control Register
0xFFFF0004  Receiver Data Register
0xFFFF0008  Transmitter Control Register
0xFFFF000C  Transmitter Data Register
```

### Our Simulated Voting Terminal Registers

```
mmio_ctrl_reg  (simulates 0xFFFF0000): write 1 to activate terminal
mmio_data_reg  (simulates 0xFFFF0004): write vote value (1-5)
mmio_stat_reg  (simulates 0xFFFF0008): 0=idle, 2=active, 3=complete
```

Real driver code vs our simulation:
```mips
# Real driver:              # Our simulation:
lui  $t0, 0xFFFF            la   $t1, mmio_ctrl_reg
li   $t1, 1                 li   $t0, 1
sw   $t1, 0($t0)            sw   $t0, 0($t1)
```
The `sw` instruction is **identical**. Only the address differs. This is the insight of MMIO.

### MMIO State Machine

```
IDLE -> [write ctrl=1] -> ACTIVE -> [write data=vote] -> DATA_READY
                                                       -> [set stat=3] -> COMPLETE
```

---

## 9. Module: liveUpdate — Timer ISR Simulation

### Real vs Simulated

Real hardware:
1. Timer register counts down
2. Reaches zero → generates interrupt
3. CPU saves PC + status
4. Jumps to ISR
5. ISR refreshes display
6. Returns (`eret`)

Our simulation:
```mips
lu_loop:
  bge $s0, $s1, done         # stop when tick >= total
  addi $s0, $s0, 1           # tick++

  div  $s0, $s2              # HI = tick mod interval
  mfhi $t0                   # get remainder
  bne  $t0, $zero, lu_loop   # skip if not a refresh tick

  jal displayResults          # our "ISR": refresh the display
  j   lu_loop
```

**Modulo check**: `tick mod interval == 0` means it's a refresh tick. Uses `div` and `mfhi`.

---

## 10. Register Calling Convention

| Register Group | Convention | Responsibility |
|---|---|---|
| `$t0`–`$t9` | Temporary | Caller saves if needed |
| `$s0`–`$s7` | Saved | Callee MUST save and restore |
| `$a0`–`$a3` | Arguments | Caller sets before `jal` |
| `$v0`–`$v1` | Return values | Callee sets before `jr $ra` |
| `$ra` | Return address | Callee saves before calling sub-procedures |

### Stack Frame Pattern Used Throughout

```mips
proc:
  addi $sp, $sp, -8          # grow stack (allocate frame)
  sw   $ra, 4($sp)           # save return address
  sw   $s0, 0($sp)           # save $s0

  # ... procedure body ...

  lw   $s0, 0($sp)           # restore $s0
  lw   $ra, 4($sp)           # restore return address
  addi $sp, $sp, 8           # shrink stack (deallocate frame)
  jr   $ra                   # return to caller
```

---

## 11. Key MIPS Instructions Reference

| Instruction | Meaning | Used For |
|---|---|---|
| `la $t, label` | Load address | Getting array base addresses |
| `lw $t, 0($s)` | Load word (4 bytes) | Reading array elements |
| `sw $t, 0($s)` | Store word (4 bytes) | Writing array elements |
| `sll $t, $s, 2` | Shift left × 4 | Computing array byte offsets |
| `div $s, $t` | HI=rem, LO=quot | Average and modulo checks |
| `mflo $t` | Get quotient | After div |
| `mfhi $t` | Get remainder | Timer modulo check |
| `beq/bne/blt/bge` | Conditional branches | Loops and validation |
| `jal label` | Call procedure | Jumping to modules |
| `jr $ra` | Return from procedure | End of each module |
| `j label` | Unconditional jump | Loop back |
