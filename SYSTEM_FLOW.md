# System Flow Diagrams — Voting System Simulator

> ASCII diagrams for all major program flows.

---

## 1. Top-Level Program Flow

```
╔══════════════════════════════════╗
║       PROGRAM START (main)       ║
╚══════════════════════════════════╝
               │
               ▼
╔══════════════════════════════════╗
║         displayMenu()            ║
║   (print menu, read choice)      ║
╚══════════════════════════════════╝
               │
               ▼
         ┌─────────┐
         │ choice  │
         └────┬────┘
              │
    ┌─────────┼────────────────────────────────┐
    │         │         │        │        │     │      │      │
    ▼         ▼         ▼        ▼        ▼     ▼      ▼      ▼
   [0]       [1]       [2]      [3]      [4]   [5]    [6]    [7]
  EXIT    castVote dispResults calcStats findWin reset  mmio  live
               │         │         │        │     │     │      │
               └─────────┴─────────┴────────┴─────┴─────┴──────┘
                                       │
                                       ▼
                                 [back to menu]
```

---

## 2. Vote Casting Flow (castVote)

```
castVote()
     │
     ▼
Print candidate list (loop i=0..4)
     │
     ▼
Read user input (syscall 5)
     │
     ├──── input < 1 ──────────────────────► Print error
     │                                            │
     ├──── input > 5 ──────────────────────► Print error
     │                                            │
     │ valid                                      │
     ▼                                            │
Convert to 0-based: index = input - 1             │
     │                                            │
     ▼                                            │
Compute address: vote_counts + (index × 4)        │
     │                                            │
     ▼                                            │
lw  current = memory[address]                     │
addi current += 1                                 │
sw  memory[address] = current                     │
     │                                            │
     ▼                                            │
total_votes += 1                                  │
     │                                            │
     ▼                                            │
Print success message ◄───────────────────────────┘
     │
     ▼
return
```

---

## 3. Results Display Flow (displayResults)

```
displayResults()
     │
     ▼
i = 0
     │
     ▼
┌────────────────────────┐
│   OUTER LOOP           │
│   i < 5 ?              │
└──────────┬─────────────┘
     NO    │    YES
     │     ▼
     │   Load name pointer: cand_names[i]
     │   Dereference and print name
     │         │
     │         ▼
     │   Load vote count: vote_counts[i]  ──► $t4
     │   Print count
     │         │
     │         ▼
     │   j = 0
     │         │
     │         ▼
     │   ┌─────────────────────────┐
     │   │  INNER LOOP (bar chart) │
     │   │  j < vote_count ?       │
     │   └──────────┬──────────────┘
     │        NO    │   YES
     │        │     ▼
     │        │   Print '#'
     │        │   j++
     │        │   (loop back)
     │        │
     │   ◄────┘ (inner done)
     │   Print newline
     │   i++
     │   (outer loop back)
     │
     ▼
Print total votes
return
```

---

## 4. Statistics Flow (calculateStatistics) — Single Pass

```
calculateStatistics()
     │
     ▼
Seed from vote_counts[0]:
  max     = vote_counts[0]
  min     = vote_counts[0]
  sum     = vote_counts[0]
  top_idx = 0
  i       = 1
     │
     ▼
┌────────────────────────────────────┐
│  STATS LOOP  (i = 1..4)           │
│  i < 5 ?                           │
└──────────────┬─────────────────────┘
    NO         │    YES
     │         ▼
     │   current = vote_counts[i]
     │         │
     │         ├─── current > max? ──YES──► max = current; top_idx = i
     │         │
     │         ├─── current < min? ──YES──► min = current
     │         │
     │         └─── sum += current
     │               │
     │              i++
     │         (loop back)
     │
     ▼
Compute: average = sum / 5  (div instruction, mflo)
Compute: percent = (max × 100) / total_votes
     │
     ▼
Print: total, max, min, avg, top candidate, percent
     │
     ▼
return
```

---

## 5. Winner Detection Flow (findWinner)

```
findWinner()
     │
     ▼
total_votes == 0? ──YES──► Print "no votes yet" ──► return
     │
    NO
     │
     ▼
── PHASE 1: Find maximum ──────────────────────────────
  max = vote_counts[0]; winner_idx = 0
  For i = 1..4:
    vote_counts[i] > max? ──YES──► max = vote_counts[i]; winner_idx = i
     │
     ▼
── PHASE 2: Count at maximum ──────────────────────────
  tie_count = 0
  For i = 0..4:
    vote_counts[i] == max? ──YES──► tie_count++
     │
     ▼
── DECISION ────────────────────────────────────────────
     │
     ├── tie_count == 1 ──► Print "WINNER: <name>, votes: <max>"
     │
     └── tie_count  > 1 ──► Print "TIE! candidates with <max> votes:"
                             For i = 0..4:
                               vote_counts[i] == max?
                               YES: Print "Tied: <name>"
     │
     ▼
return
```

---

## 6. Reset Election Flow (resetElection)

```
resetElection()
     │
     ▼
Print WARNING message
     │
     ▼
Read confirmation (syscall 5)
     │
     ├── input != 1 ──► Print "Cancelled" ──► return
     │
     │  input == 1
     ▼
i = 0
base = address of vote_counts
     │
     ▼
┌──────────────────────────────────────────────┐
│  RESET LOOP  (i = 0..4)                     │
│  i < 5 ?                                     │
└────────────────┬─────────────────────────────┘
      NO         │    YES
       │         ▼
       │   Print "Clearing index [i] -> 0"
       │         │
       │         ▼
       │   offset  = i × 4          (sll i, 2)
       │   address = base + offset  (add)
       │   memory[address] = 0      (sw $zero)
       │         │
       │        i++
       │   (loop back)
       │
       ▼
total_votes        = 0
mmio_ctrl_reg      = 0
mmio_data_reg      = 0
mmio_stat_reg      = 0
timer_counter      = 0
       │
       ▼
Print "RESET COMPLETE"
       │
       ▼
return
```

---

## 7. MMIO Terminal Simulation Flow (simulateTerminal)

```
simulateTerminal()
     │
     ▼
Print MMIO Register Map (educational display)
     │
     ▼
Read Terminal ID (1, 2, or 3)
     │
     ├── ID < 1 or > 3 ──► Print "Invalid" ──► return
     │
    valid
     │
     ▼
── PHASE 1: ACTIVATE ───────────────────────────────────
Write 1 to mmio_ctrl_reg   (simulates: sw $t0, 0xFFFF0000)
Write 2 to mmio_stat_reg   (STATUS = ACTIVE)
Store terminal ID in mmio_active_term
Print "[MMIO] Terminal N -> STATUS: ACTIVE"
     │
     ▼
── PHASE 2: READ VOTE ──────────────────────────────────
Read vote value (1-5) from user
     │
     ├── vote < 1 or > 5 ──► Print "Invalid vote" ──► return
     │
    valid
     │
     ▼
── PHASE 3: WRITE DATA ─────────────────────────────────
Write vote to mmio_data_reg  (simulates: sw $t2, 0xFFFF0004)
Print "[MMIO] Writing vote to Data Register..."
     │
     ▼
── PHASE 4: COMMIT ─────────────────────────────────────
Write 3 to mmio_stat_reg     (STATUS = COMPLETE)
Print "[MMIO] Status Register -> COMPLETE"
Print "[MMIO] Terminal N -> STATUS: COMPLETE"
     │
     ▼
Record vote in vote_counts[]
Increment total_votes
     │
     ▼
return
```

---

## 8. Live Update Simulation Flow (liveUpdate)

```
liveUpdate()
     │
     ▼
Print concept explanation
     │
     ▼
Read total rounds (1-10)
     │
     ▼
tick = 0; interval = update_interval (3)
     │
     ▼
┌─────────────────────────────────────────┐
│  TIMER LOOP                            │
│  tick < total_rounds ?                 │
└──────────────────┬──────────────────────┘
       NO          │    YES
        │          ▼
        │      tick++
        │      Save to timer_counter in memory
        │          │
        │          ▼
        │      Print "[TICK] Timer counter = <tick>"
        │          │
        │          ▼
        │      tick mod interval == 0 ?
        │          │
        │    NO    │    YES
        │    │     ▼
        │    │  Print "[ISR] Timer interrupt fired..."
        │    │  jal displayResults    <- simulated ISR
        │    │          │
        │    └──────────┘
        │   (loop back)
        │
        ▼
Print "Simulation complete"
return
```

---

## 9. Stack Memory Layout During Procedure Calls

```
HIGH ADDRESSES
   +──────────────+
   │  caller data │
   +──────────────+  <- $sp before entering procedure
   │  saved $ra   │  <- $sp + 4
   │  saved $s0   │  <- $sp + 0  (current $sp points here)
   +──────────────+
   │  (available) │
LOW ADDRESSES

Allocation:   addi $sp, $sp, -8   (grow stack downward)
Deallocation: addi $sp, $sp, 8    (shrink stack upward)
```

For procedures with more saved registers (calculateStatistics):
```
   +──────────────+  <- before entry
   │  saved $ra   │  <- $sp + 20
   │  saved $s0   │  <- $sp + 16
   │  saved $s1   │  <- $sp + 12
   │  saved $s2   │  <- $sp + 8
   │  saved $s3   │  <- $sp + 4
   │  saved $s4   │  <- $sp + 0   (current $sp)
   +──────────────+
```

---

## 10. Memory Map of Data Segment

```
Data Segment (approximately):
┌──────────────────────────────────────────────────────────┐
│ cand1_name:  "Alice Johnson\0"     (14 bytes)            │
│ cand2_name:  "Bob Smith\0"         (10 bytes)            │
│ cand3_name:  "Carol Williams\0"    (15 bytes)            │
│ cand4_name:  "David Brown\0"       (12 bytes)            │
│ cand5_name:  "Eva Martinez\0"      (13 bytes)            │
├──────────────────────────────────────────────────────────┤
│ cand_names:  [addr1][addr2][addr3][addr4][addr5]         │
│              20 bytes (5 × 4-byte pointers)              │
├──────────────────────────────────────────────────────────┤
│ vote_counts: [0][0][0][0][0]       (20 bytes)            │
│              (initially all zero)                         │
├──────────────────────────────────────────────────────────┤
│ NUM_CANDS:   5                     (4 bytes)             │
│ total_votes: 0                     (4 bytes)             │
├──────────────────────────────────────────────────────────┤
│ mmio_ctrl_reg:    0                (4 bytes)             │
│ mmio_data_reg:    0                (4 bytes)             │
│ mmio_stat_reg:    0                (4 bytes)             │
│ mmio_active_term: 0                (4 bytes)             │
│ terminal_states:  [1][1][1]        (12 bytes)            │
├──────────────────────────────────────────────────────────┤
│ timer_counter:    0                (4 bytes)             │
│ update_interval:  3                (4 bytes)             │
├──────────────────────────────────────────────────────────┤
│ [All UI string messages...]        (~2000 bytes)         │
└──────────────────────────────────────────────────────────┘
```
