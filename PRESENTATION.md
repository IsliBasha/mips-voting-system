# Presentation Outline
## Voting System Simulator in MIPS Assembly

> Use this outline as a script for your class presentation. Each section includes talking points and suggested slide content.

---

## SLIDE 1 — Title Slide

**Title**: Electronic Voting System Simulator  
**Subtitle**: MIPS Assembly Language Project  
**Course**: Computer Organization / Assembly Language Programming  
**Author**: [Your Name]  
**Date**: [Date]  
**Tool**: MARS MIPS Simulator v4.5

*Talking point: "Today I will present a fully functional voting system built entirely in MIPS Assembly — no C, no Python, just raw machine instructions."*

---

## SECTION 1 — Introduction

### What is Electronic Voting?

Electronic voting systems replace paper ballots with digital interfaces. They must:
- Accurately record every vote
- Prevent invalid input
- Produce verifiable results
- Be auditable and transparent

Modern voting machines run firmware written in low-level languages — making this project realistic and relevant.

### Why MIPS Assembly?

| Reason | Explanation |
|---|---|
| **Hardware visibility** | Every instruction maps directly to a CPU operation |
| **Memory control** | We explicitly manage arrays, pointers, and addresses |
| **No abstractions** | No garbage collector, no runtime, no hidden operations |
| **Industry relevance** | Embedded voting terminals run firmware at this level |
| **Educational depth** | Teaches what high-level languages hide from you |

---

## SECTION 2 — Project Overview

### System Purpose

Simulate a complete election cycle:
1. Open voting → accept votes from users
2. Record votes → store in memory arrays
3. Compute statistics → max, min, average, percentage
4. Declare winner → with tie handling
5. Reset for next election → zero all memory

### Main Components

```
+------------------+
| Main Menu        | <- Entry point, dispatch loop
+------------------+
        |
   +----+-----+------+-------+--------+--------+--------+
   |          |      |       |        |        |        |
Cast       Results  Stats  Winner  Reset    MMIO   Timer
Vote                                        Demo   Sim
```

### Candidates

Five candidates are pre-loaded:
1. Alice Johnson
2. Bob Smith
3. Carol Williams
4. David Brown
5. Eva Martinez

---

## SECTION 3 — System Flow Diagrams

### 3.1 Overall Program Flow

```
START
  |
  v
[displayMenu] -----> reads integer 0-7
  |
  |-- 1 --> [castVote] -------> validate -> increment array -> display confirm
  |-- 2 --> [displayResults] -> loop all candidates -> print count + bar chart
  |-- 3 --> [calculateStats] -> single-pass O(n) -> print max/min/avg/pct
  |-- 4 --> [findWinner] -----> two-phase scan -> declare winner or tie
  |-- 5 --> [resetElection] --> confirm -> zero loop -> reset MMIO
  |-- 6 --> [simulateTerminal] -> MMIO register walk-through
  |-- 7 --> [liveUpdate] -----> timer loop -> modulo check -> ISR refresh
  |-- 0 --> EXIT
  |
  v
[back to displayMenu]
```

### 3.2 Vote Casting Flow

```
User enters number (1-5)
        |
   [VALIDATE]
   1 <= n <= 5?
    /        \
  NO          YES
  |            |
print        Convert to 0-based index (n-1)
error        Compute address: vote_counts + index*4
             Load current count from memory (lw)
             Increment count (addi)
             Store back to memory (sw)
             Increment total_votes
             Print success message
        |
   [return to menu]
```

### 3.3 Statistics Flow

```
Seed: max = min = sum = vote_counts[0]; top_idx = 0

i = 1
   |
   v
[LOOP: i < 5?] --NO--> compute average = sum / 5
   |                         |
  YES                    print stats
   |
Load vote_counts[i]
   |
   +--> current > max? --YES--> max = current; top_idx = i
   |
   +--> current < min? --YES--> min = current
   |
   +--> sum += current
   |
   +--> i++
   |
  [back to loop top]
```

### 3.4 Winner Detection Flow

```
PHASE 1: Find maximum
  max = vote_counts[0]
  scan i=1..4: if vote_counts[i] > max -> update max and winner_idx

PHASE 2: Count candidates at maximum
  tie_count = 0
  scan i=0..4: if vote_counts[i] == max -> tie_count++

DECISION:
  tie_count == 1? --> print single winner (winner_idx)
  tie_count  > 1? --> print all tied candidates
```

### 3.5 Reset Election Flow

```
Display warning
  |
Read confirmation (1=yes, 0=no)
  |
  +-- 0 --> print "cancelled" --> return
  |
  +-- 1 --> i = 0
             |
             [LOOP: i < 5?]
               |
              YES: compute address = vote_counts + i*4
                   sw $zero, 0(address)   <- zero the memory
                   print progress message
                   i++
             NO: exit loop
             |
             sw $zero to total_votes
             sw $zero to all MMIO registers
             print "RESET COMPLETE"
```

---

## SECTION 4 — Main Features Demo

### Feature 1: Cast Vote
- Shows numbered candidate list
- Reads integer 1–5
- Validates range (rejects anything outside)
- Increments `vote_counts[choice-1]` and `total_votes`
- **Key pattern**: `sll + add + lw + addi + sw`

### Feature 2: View Results
- Loops all 5 candidates
- Shows vote count as number and as `#` bar chart
- **Key pattern**: nested loops, inner loop for bar chart

### Feature 3: Statistics
- Single-pass O(n) algorithm
- Shows max, min, average, leading candidate, vote percentage
- **Key MIPS**: `div` instruction, `mflo`/`mfhi`

### Feature 4: Winner Declaration
- Two-phase algorithm for tie safety
- Lists all tied candidates if tie detected
- **Key pattern**: two sequential loops, comparison

### Feature 5: Reset Election
- Explicit array zeroing loop
- Shows progress per element
- Resets MMIO registers
- **Key pattern**: `sw $zero, 0(address)` in a loop

### Feature 6: MMIO Terminal Simulation
- Shows the 3-register MMIO protocol
- Demonstrates Control → Data → Status sequence
- **Key concept**: sw to a fixed address = device control

### Feature 7: Live Update
- Software timer loop
- Every N ticks calls `displayResults` (simulates ISR)
- **Key MIPS**: `div` + `mfhi` for modulo check

---

## SECTION 5 — Arrays and Memory Explanation

### What is an Array in MIPS?

MIPS has no built-in array type. An array is just:
- A label marking a memory location
- A sequence of consecutive bytes/words
- Accessed by computing `base_address + index * element_size`

### vote_counts Array

```
Address:    [base]  [base+4] [base+8] [base+12] [base+16]
Label:       vote_counts
Candidate:   Alice   Bob     Carol    David      Eva
Initial:       0       0       0        0          0
After votes:   3       1       2        0          1
```

### cand_names — Array of Pointers

```
Address:   [base]    [base+4]   [base+8]   [base+12]  [base+16]
Value:     ptr1      ptr2       ptr3       ptr4       ptr5
           |         |
           v         v
      "Alice..."  "Bob..."
```

Reading `cand_names[2]` (Carol):
```mips
la  $t1, cand_names        # t1 = base of pointer array
sll $t2, $zero, 2         # t2 = 2 * 4 = 8
add $t2, $t2, $t1         # t2 = base + 8
lw  $a0, 0($t2)           # a0 = memory[base+8] = address of "Carol..."
li  $v0, 4
syscall                    # print "Carol Williams"
```

### Stack Memory

The stack stores procedure call state. It grows **downward** (toward lower addresses).

```
High addresses:  previous frames
                 ...
$sp + 4:  [saved $ra]
$sp + 0:  [saved $s0]   <- current $sp points here
Low addresses:   (available for next frame)
```

Pushing: `addi $sp, $sp, -8`  (decrease sp = allocate space)  
Popping: `addi $sp, $sp, 8`   (increase sp = free space)

---

## SECTION 6 — Statistics Module Deep Dive

### Algorithm Explanation for Presentation

*"The statistics module uses a single-pass algorithm — we loop through the 5 vote counts exactly once and compute everything simultaneously."*

```
Before loop:
  max = vote_counts[0] = 3   (Alice's votes)
  min = vote_counts[0] = 3
  sum = vote_counts[0] = 3

i=1 (Bob=1):   1 > 3? No. 1 < 3? Yes -> min=1. sum=3+1=4
i=2 (Carol=2): 2 > 3? No. 2 < 1? No.        sum=4+2=6
i=3 (David=0): 0 > 3? No. 0 < 1? Yes -> min=0. sum=6+0=6
i=4 (Eva=1):   1 > 3? No. 1 < 0? No.        sum=6+1=7

average = 7 / 5 = 1 (integer division)
top_idx = 0 (Alice, she had 3 from the start)
```

### Pseudo-code for Presentation

```
function calculateStatistics():
    max = min = sum = vote_counts[0]
    top_idx = 0

    for i from 1 to NUM_CANDIDATES - 1:
        current = vote_counts[i]

        if current > max:
            max = current
            top_idx = i

        if current < min:
            min = current

        sum = sum + current

    average = sum / NUM_CANDIDATES   # integer division

    print "Highest:", max
    print "Lowest: ", min
    print "Average:", average
    print "Leader: ", candidate_names[top_idx]
    print "Share:  ", (max * 100) / total_votes, "%"
```

### MIPS Implementation Highlight

```mips
# Core comparison in the loop:
ble  $t4, $s1, stats_min   # if current <= max, skip update
move $s1, $t4              # max = current
move $s4, $s0              # top_idx = i
stats_min:
bge  $t4, $s2, stats_sum   # if current >= min, skip update
move $s2, $t4              # min = current
stats_sum:
add  $s3, $s3, $t4         # sum += current
```

---

## SECTION 7 — Reset Election Module Deep Dive

### Why This Module is Important

*"The Reset module demonstrates one of the most fundamental operations in systems programming: explicitly clearing memory. This is what embedded firmware does every time a device powers up or needs to re-initialize."*

### Pseudo-code for Presentation

```
function resetElection():
    display WARNING message
    ask "Are you sure? (1=Yes, 0=No)"
    read confirmation

    if confirmation != 1:
        display "Cancelled"
        return

    base = address of vote_counts[0]

    for i from 0 to NUM_CANDIDATES - 1:
        address = base + (i * 4)        # compute element address
        memory[address] = 0             # write zero to memory
        display "Clearing index [i] -> 0"

    total_votes = 0
    mmio_control_register = 0
    mmio_data_register = 0
    mmio_status_register = 0
    timer_counter = 0

    display "RESET COMPLETE"
```

### The Core Memory Write Operation

```mips
# For each index i:
sll $t1, $s0, 2       # byte offset = i * 4
add $t2, $t0, $t1     # effective address = base + offset
sw  $zero, 0($t2)     # write 0 to memory
```

Three MIPS instructions replace what C writes as one line: `arr[i] = 0;`

This illustrates what the compiler does behind the scenes for you in C.

### Verification

After reset, all of these are zero:
- `vote_counts[0]` through `vote_counts[4]`
- `total_votes`
- `mmio_ctrl_reg`, `mmio_data_reg`, `mmio_stat_reg`
- `timer_counter`

---

## SECTION 8 — MARS Simulator Screenshots

> Suggested screenshot locations during your demo:

| Screenshot | When to capture | What to show |
|---|---|---|
| Menu screen | Program starts | Full menu banner |
| Voting process | After selecting option 1 | Candidate list + input prompt |
| Results output | After option 2 | Bar chart for multiple candidates |
| Statistics output | After option 3 | All stats lines |
| Winner declared | After option 4 | Winner name and vote count |
| Tie scenario | Give 2 candidates same votes, then option 4 | Tie message and both names |
| Reset in progress | During option 5 | Clearing progress lines |
| MMIO walk-through | During option 6 | Register state transitions |
| Live update ticks | During option 7 | Tick counter + refresh output |

**Tip**: Use MARS **Data Segment** view to show `vote_counts` changing in real-time as votes are cast.

---

## SECTION 9 — Challenges Faced

| Challenge | Description | Solution |
|---|---|---|
| **Register management** | MIPS has only 32 registers; complex procedures need more | Used `$s` registers (callee-saved) for loop counters; saved/restored on stack |
| **Stack discipline** | Forgot to save `$ra` before calling sub-procedures | Systematic prologue/epilogue in every procedure |
| **Array addressing** | Confused byte offset vs element index | Always use `sll $t, $i, 2` pattern; drew memory diagrams |
| **Pointer arrays** | `lw` gives address, then need another `lw`/syscall | Two-step dereference: load pointer, then use pointer |
| **Tie detection** | Can't detect tie in one pass | Two-phase algorithm: first find max, then count at max |
| **Division by zero** | Statistics fail if no votes cast | Guard: `beq total_votes, $zero, skip` before every div |
| **MMIO simulation** | Real MMIO addresses inaccessible without Tools menu | Used `.data` variables with identical `sw` instructions |
| **Timer realism** | No hardware timer in MARS | Software loop + modulo check emulates periodic firing |
| **Debugging branches** | Wrong branch direction caused infinite loops | Used MARS F7 single-step + register view |
| **Input validation** | Invalid input corrupted memory | Added `blt`/`bgt` bounds check before every array write |

---

## SECTION 10 — Conclusion

### What Was Learned

1. **Memory is just bytes**: Arrays, strings, and pointers are all patterns of memory access
2. **No magic**: Everything a high-level language does for you, assembly does explicitly
3. **Calling convention is a contract**: Breaking it silently corrupts the program
4. **MMIO is elegant**: Device control via ordinary `lw`/`sw` is simple and powerful
5. **Validation is critical**: MIPS will happily corrupt memory with an out-of-range index

### Importance of Low-Level Programming

- Embedded systems (medical devices, voting machines, aerospace) run firmware at this level
- Understanding assembly makes you a better high-level programmer
- Debugging optimized code requires reading assembly output
- Security research requires understanding memory layout and control flow

### Future Improvements

1. Dynamic candidate count using heap memory
2. Voter authentication via ID hash table
3. File output using MARS syscalls 13–16
4. Graphical bar chart using MARS Bitmap Display
5. Real MMIO via MARS Keyboard and Display tool
6. Timestamp each vote with a simulated RTC

---

*End of Presentation*
