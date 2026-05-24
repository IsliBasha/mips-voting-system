# Memory Layout Explanation — Voting System Simulator

> Detailed breakdown of how data is organized in memory and how the stack is used.

---

## 1. MIPS Memory Map Overview

MIPS uses a 32-bit address space divided into segments:

```
0xFFFFFFFF  ┌──────────────────────────────┐
            │  Kernel Space                │
            │  (OS and device registers)   │
0xFFFF0000  │  MMIO: keyboard/display      │ <- Real MARS MMIO
            ├──────────────────────────────┤
            │  Stack Segment               │ <- grows downward
            │  ($sp starts near top)       │
0x7FFFFFFF  ├──────────────────────────────┤
            │                              │
            │  (unused / heap area)        │
            │                              │
0x10010000  ├──────────────────────────────┤
            │  .data Segment               │ <- our variables
            │  (static data)               │
0x10000000  ├──────────────────────────────┤
            │  .text Segment               │ <- our instructions
            │  (program code)              │
0x00400000  └──────────────────────────────┘
```

**Key addresses in MARS defaults:**
- Text segment starts at: `0x00400000`
- Data segment starts at: `0x10010000`
- Stack pointer initial:  `0x7FFFFFFC`

---

## 2. Data Segment Layout (our .data section)

Variables are laid out in the order they appear in the `.data` section:

```
0x10010000: cand1_name   = "Alice Johnson\0"      (14 bytes)
0x1001000E: cand2_name   = "Bob Smith\0"           (10 bytes)
0x10010018: cand3_name   = "Carol Williams\0"      (15 bytes)
0x10010027: cand4_name   = "David Brown\0"         (12 bytes)
0x10010033: cand5_name   = "Eva Martinez\0"        (13 bytes)

            [3-byte padding to next word boundary]

0x10010040: cand_names[0] = 0x10010000   (ptr to Alice)
0x10010044: cand_names[1] = 0x1001000E   (ptr to Bob)
0x10010048: cand_names[2] = 0x10010018   (ptr to Carol)
0x1001004C: cand_names[3] = 0x10010027   (ptr to David)
0x10010050: cand_names[4] = 0x10010033   (ptr to Eva)

0x10010054: vote_counts[0] = 0x00000000  (Alice's votes)
0x10010058: vote_counts[1] = 0x00000000  (Bob's votes)
0x1001005C: vote_counts[2] = 0x00000000  (Carol's votes)
0x10010060: vote_counts[3] = 0x00000000  (David's votes)
0x10010064: vote_counts[4] = 0x00000000  (Eva's votes)

0x10010068: NUM_CANDS      = 0x00000005  (constant: 5)
0x1001006C: total_votes    = 0x00000000  (running total)

0x10010070: mmio_ctrl_reg      = 0x00000000
0x10010074: mmio_data_reg      = 0x00000000
0x10010078: mmio_stat_reg      = 0x00000000
0x1001007C: mmio_active_term   = 0x00000000

0x10010080: terminal_states[0] = 0x00000001  (terminal 1: waiting)
0x10010084: terminal_states[1] = 0x00000001  (terminal 2: waiting)
0x10010088: terminal_states[2] = 0x00000001  (terminal 3: waiting)

0x1001008C: timer_counter  = 0x00000000
0x10010090: update_interval = 0x00000003

[... UI strings follow ...]
```

**Note**: Exact addresses depend on the order strings appear and word-alignment padding. Use MARS **Data Segment** viewer to see live values.

---

## 3. Array Addressing — Worked Examples

### vote_counts Array

```
Base address: la $t0, vote_counts  -> $t0 = 0x10010054

Element 0 (Alice):
  offset = 0 * 4 = 0
  address = 0x10010054 + 0 = 0x10010054
  instruction: lw $t4, 0($t0)

Element 2 (Carol):
  offset = 2 * 4 = 8
  sll $t2, $s0, 2  -> $t2 = 8  (i=2, shift left 2 = ×4)
  address = 0x10010054 + 8 = 0x1001005C
  instructions:
    sll $t2, $s0, 2       ; $t2 = 8
    add $t3, $t0, $t2     ; $t3 = 0x1001005C
    lw  $t4, 0($t3)       ; $t4 = vote_counts[2]

Element 4 (Eva):
  offset = 4 * 4 = 16 = 0x10
  address = 0x10010054 + 0x10 = 0x10010064
```

### cand_names Pointer Array (Two-Level Access)

```
Base address: la $t1, cand_names  -> $t1 = 0x10010040

To get "Carol Williams" (index 2):

Step 1: Find pointer location
  sll $t2, $s0, 2    ; $t2 = 2*4 = 8
  add $t3, $t1, $t2  ; $t3 = 0x10010040 + 8 = 0x10010048
  lw  $a0, 0($t3)    ; $a0 = memory[0x10010048] = 0x10010018

Step 2: Use the pointer — $a0 already holds the string address
  li $v0, 4
  syscall            ; prints "Carol Williams" from address 0x10010018
```

Visual representation:
```
cand_names[2]         cand3_name
┌──────────────┐      ┌───────────────────┐
│ 0x10010018   │ ──►  │ Carol Williams\0  │
└──────────────┘      └───────────────────┘
0x10010048
```

---

## 4. Stack Frame Diagrams

### Simple Procedure (displayMenu, castVote)

```
Before call:
  High address
  ├──────────────┤ <- old $sp (caller's frame)
  │ ...caller..  │

  addi $sp, $sp, -8

  ├──────────────┤ <- new $sp + 8 (same as old $sp)
  │ saved $ra    │ at $sp + 4
  │ saved $s0    │ at $sp + 0  <- new $sp points here
  Low address

After return:
  addi $sp, $sp, 8   (restores $sp to caller's value)
```

### Statistics Procedure (calculateStatistics) — 6 saves

```
  addi $sp, $sp, -24

  ├──────────────────────┤ <- $sp + 24 (old $sp)
  │ saved $ra            │ at $sp + 20
  │ saved $s0 (index i)  │ at $sp + 16
  │ saved $s1 (max)      │ at $sp + 12
  │ saved $s2 (min)      │ at $sp + 8
  │ saved $s3 (sum)      │ at $sp + 4
  │ saved $s4 (top_idx)  │ at $sp + 0   <- current $sp
  ├──────────────────────┤
  Low address
```

### Winner Procedure (findWinner) — 5 saves

```
  addi $sp, $sp, -20

  ├────────────────────────────┤ <- $sp + 20 (old $sp)
  │ saved $ra                  │ at $sp + 16
  │ saved $s0 (loop index i)   │ at $sp + 12
  │ saved $s1 (max_votes)      │ at $sp + 8
  │ saved $s2 (winner_idx)     │ at $sp + 4
  │ saved $s3 (tie_count)      │ at $sp + 0  <- current $sp
  ├────────────────────────────┤
  Low address
```

### Live Update Procedure (liveUpdate) — 4 saves

```
  addi $sp, $sp, -16

  ├────────────────────────────┤ <- $sp + 16 (old $sp)
  │ saved $ra                  │ at $sp + 12
  │ saved $s0 (tick counter)   │ at $sp + 8
  │ saved $s1 (total ticks)    │ at $sp + 4
  │ saved $s2 (interval)       │ at $sp + 0  <- current $sp
  ├────────────────────────────┤
  Low address
```

---

## 5. Why $ra Must Be Saved

`jal` (jump and link) stores the return address in `$ra`.

**Problem scenario without saving $ra**:
```mips
main:
    jal displayMenu       ; $ra = main's return point
    ...
    jal castVote          ; $ra = main's next instruction (OVERWRITES!)
                          ; castVote now uses wrong $ra -> crash!
```

**Solution**: save $ra at the start of any procedure that calls sub-procedures:
```mips
castVote:
    addi $sp, $sp, -8
    sw   $ra, 4($sp)   ; save $ra BEFORE calling displayResults
    ...
    # jal something inside   ; overwrites $ra
    ...
    lw   $ra, 4($sp)   ; restore original $ra
    addi $sp, $sp, 8
    jr   $ra            ; return correctly
```

---

## 6. MMIO Register Map (Simulated)

```
Conceptual MMIO address space for our voting terminal:

0xFFFF0000  ┌────────────────────────────────┐
            │ Control Register               │
            │  Write 0: terminal idle        │
            │  Write 1: terminal activate    │
            │  Write 2: commit and finalize  │
0xFFFF0004  ├────────────────────────────────┤
            │ Data Register                  │
            │  Write vote value (1-5)        │
            │  Read: last written value      │
0xFFFF0008  ├────────────────────────────────┤
            │ Status Register (conceptually  │
            │  read-only in real hardware)   │
            │  0 = IDLE                      │
            │  1 = WAITING                   │
            │  2 = ACTIVE                    │
            │  3 = COMPLETE                  │
0xFFFF000C  └────────────────────────────────┘

Our simulation maps these to:
  mmio_ctrl_reg    (in .data) = 0x10010070
  mmio_data_reg    (in .data) = 0x10010074
  mmio_stat_reg    (in .data) = 0x10010078

The sw instructions used are identical to what real drivers write.
```

---

## 7. Text Segment Layout

Instructions are 4 bytes each, packed sequentially:

```
0x00400000  ┌──────────────────────────────────┐
            │ main:                            │
            │   [instructions for main loop]   │
            │   ...                            │
            ├──────────────────────────────────┤
            │ displayMenu:                     │
            │   [instructions]                 │
            │   ...                            │
            ├──────────────────────────────────┤
            │ castVote:                        │
            │   [instructions]                 │
            │   ...                            │
            ├──────────────────────────────────┤
            │ displayResults:                  │
            │   [instructions]                 │
            ├──────────────────────────────────┤
            │ calculateStatistics:             │
            │   [instructions]                 │
            ├──────────────────────────────────┤
            │ findWinner:                      │
            │   [instructions]                 │
            ├──────────────────────────────────┤
            │ resetElection:                   │
            │   [instructions]                 │
            ├──────────────────────────────────┤
            │ simulateTerminal:                │
            │   [instructions]                 │
            ├──────────────────────────────────┤
            │ liveUpdate:                      │
            │   [instructions]                 │
            └──────────────────────────────────┘
```

**Tip**: In MARS, open **Text Segment** view to see every instruction's address and encoding.

---

## 8. MARS Memory Viewers — How to Use

### Data Segment Viewer
- View menu → Data Segment
- Set format to **Decimal** to see vote counts easily
- Find `vote_counts` by looking at the data segment around `0x10010054`
- Watch values change as you cast votes

### Text Segment Viewer
- View menu → Text Segment
- Shows each instruction's:
  - Address
  - Machine code encoding (32-bit hex)
  - MIPS instruction mnemonic
  - Source line comment

### Register Display
- Always visible in MARS
- Watch `$sp` change when entering/leaving procedures
- Watch `$t` registers during array access
- Watch `$s` registers persist across calls (callee-saved)

### Single-Step Debugging
- Press F7 to execute one instruction
- Observe how `sll + add + lw` computes array address
- Observe how `div + mflo` computes quotient
- Trace the stack pointer through procedure calls
