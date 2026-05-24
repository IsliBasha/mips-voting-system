# Sample Execution Walkthrough — Voting System Simulator

> Step-by-step simulation of a complete election run with expected console output.

---

## Setup

Open MARS, load `voting_system.asm`, press **F3** (Assemble), then **F5** (Run).

---

## Step 1 — Program Starts, Main Menu Appears

```
============================================================
  +----------------------------------------------------------+
  |     ELECTRONIC VOTING SYSTEM SIMULATOR  v1.0            |
  |        MIPS Assembly  |  MARS Simulator v4.5+           |
  +----------------------------------------------------------+
============================================================
  [1] Cast Your Vote
  [2] View Election Results
  [3] View Statistics
  [4] Declare Winner
  [5] Reset Election
  [6] MMIO Terminal Simulation
  [7] Live Update Simulation
  [0] Exit System
============================================================

  >> Enter choice:
```

**User types**: `1`

---

## Step 2 — Cast Vote (Alice)

```
============================================================

  [ CAST YOUR VOTE ]
  Candidates:
  [1] Alice Johnson
  [2] Bob Smith
  [3] Carol Williams
  [4] David Brown
  [5] Eva Martinez
------------------------------------------------------------

  >> Enter candidate number (1-5):
```

**User types**: `1`

```
  [OK] Vote recorded for: Alice Johnson
```

*What happened in memory*: `vote_counts[0]` changed from 0 to 1. `total_votes` changed from 0 to 1.

---

## Step 3 — Cast More Votes

Repeat option 1 several times:

| Vote # | User Input | Candidate | vote_counts after |
|---|---|---|---|
| 1 | 1 | Alice | [1,0,0,0,0] total=1 |
| 2 | 3 | Carol | [1,0,1,0,0] total=2 |
| 3 | 1 | Alice | [2,0,1,0,0] total=3 |
| 4 | 5 | Eva   | [2,0,1,0,1] total=4 |
| 5 | 2 | Bob   | [2,1,1,0,1] total=5 |
| 6 | 1 | Alice | [3,1,1,0,1] total=6 |

**Test invalid input**: Type `6` at the vote prompt:
```
  [!] Invalid candidate. Choose 1-5.
```
`vote_counts` unchanged. Program loops back to menu.

---

## Step 4 — View Election Results

**User types**: `2` at main menu

```
============================================================

  [ ELECTION RESULTS ]
============================================================
------------------------------------------------------------
  Candidate : Alice Johnson
  Votes     : 3 votes
  Chart     : ###
------------------------------------------------------------
  Candidate : Bob Smith
  Votes     : 1 votes
  Chart     : #
------------------------------------------------------------
  Candidate : Carol Williams
  Votes     : 1 votes
  Chart     : #
------------------------------------------------------------
  Candidate : David Brown
  Votes     : 0 votes
  Chart     :
------------------------------------------------------------
  Candidate : Eva Martinez
  Votes     : 1 votes
  Chart     : #
============================================================

  >> TOTAL VOTES CAST: 6 votes
============================================================
```

---

## Step 5 — View Statistics

**User types**: `3` at main menu

```
============================================================

  [ ELECTION STATISTICS ]
============================================================
  Candidates       : 5
  Total Votes      : 6 votes
------------------------------------------------------------
  Highest Votes    : 3 votes
  Lowest Votes     : 0 votes
  Average Votes    : 1 votes
  Leading Candidate: Alice Johnson
  Top Vote Share   : 50%
============================================================
```

**How was 50% calculated?**
- max = 3, total = 6
- `(3 × 100) / 6 = 300 / 6 = 50`
- MIPS: `li $t5, 100; mul $t6, $s1, $t5; div $t6, $t3; mflo $a0`

**How was average calculated?**
- sum = 3+1+1+0+1 = 6, candidates = 5
- `6 / 5 = 1` (integer division truncates decimal)
- MIPS: `div $s3, $t0; mflo $t1`

---

## Step 6 — Declare Winner

**User types**: `4` at main menu

```
============================================================

  [ WINNER DECLARATION ]
============================================================
  *** WINNER: Alice Johnson ***
  With: 3 votes
============================================================
```

**Phase 1 trace** (finding max):
```
i=0: max=3 (Alice), winner_idx=0
i=1: Bob=1, 1 > 3? No
i=2: Carol=1, 1 > 3? No
i=3: David=0, 0 > 3? No
i=4: Eva=1, 1 > 3? No
=> max=3, winner_idx=0
```

**Phase 2 trace** (counting tied):
```
i=0: Alice=3 == max(3)? YES -> tie_count=1
i=1: Bob=1   == 3? No
i=2: Carol=1 == 3? No
i=3: David=0 == 3? No
i=4: Eva=1   == 3? No
=> tie_count=1, no tie, single winner
```

---

## Step 7 — Tie Scenario Demonstration

Cast 2 more votes for Carol (to tie with Alice at 3 each):

First reset (option 5), then:
- Vote 1: Alice (1)
- Vote 2: Carol (3)
- Vote 3: Alice (1)
- Vote 4: Carol (3)
- Vote 5: Alice (1)
- Vote 6: Carol (3)

Now `vote_counts = [3, 0, 3, 0, 0]`

**User types**: `4` at main menu

```
============================================================

  [ WINNER DECLARATION ]
============================================================

  *** TIE! Multiple candidates share 3 votes ***
  Tied -> Alice Johnson
  Tied -> Carol Williams
============================================================
```

---

## Step 8 — Reset Election

**User types**: `5` at main menu

```
============================================================

  [ RESET ELECTION ]
  WARNING: This will permanently erase all vote data!
  Confirm reset? (1=Yes, 0=No):
```

**User types**: `0` (cancel)
```
  [CANCELLED] Reset aborted. Data preserved.
============================================================
```

**User types**: `5` again, then `1` (confirm)

```
  Clearing index [0] -> 0
  Clearing index [1] -> 0
  Clearing index [2] -> 0
  Clearing index [3] -> 0
  Clearing index [4] -> 0

  [RESET COMPLETE] All data cleared. Election reset.
============================================================
```

*What happened*: Five `sw $zero` instructions executed, one per array element. `total_votes = 0`. All MMIO registers = 0. `timer_counter = 0`.

---

## Step 9 — MMIO Terminal Simulation

**User types**: `6` at main menu

```
============================================================

  [ MMIO TERMINAL SIMULATION ]
  Demonstrating Memory-Mapped I/O for voting terminals.
------------------------------------------------------------
  MMIO Register Map (simulated):
    0xFFFF0000 -> Control Register  (Write: activate terminal)
    0xFFFF0004 -> Data Register     (Write: vote value 1-5)
    0xFFFF0008 -> Status Register   (Read: 0=idle 2=active 3=done)
------------------------------------------------------------
  Select Terminal ID (1-3):
```

**User types**: `2`

```
  [MMIO] Writing 0x01 to Control Register (0xFFFF0000)...
  [MMIO] Terminal 2 -> STATUS: ACTIVE
  [MMIO] Enter vote for this terminal (1-5):
```

**User types**: `4`

```
  [MMIO] Writing vote value to Data Register (0xFFFF0004)...
  [MMIO] Status Register (0xFFFF0008) -> COMPLETE. Vote committed.
  [MMIO] Terminal 2 -> STATUS: COMPLETE
============================================================
```

*What happened in memory*:
- `mmio_ctrl_reg` was written with `1`
- `mmio_stat_reg` was written with `2` (ACTIVE), then `3` (COMPLETE)
- `mmio_data_reg` was written with `4` (David Brown)
- `vote_counts[3]` was incremented (David Brown, 0-based index 3)

---

## Step 10 — Live Update Simulation

**User types**: `7` at main menu

```
============================================================

  [ LIVE UPDATE SIMULATION ]
  Simulating a hardware timer triggering periodic display refreshes.
  (Real HW: timer ISR fires every N milliseconds automatically)
------------------------------------------------------------
  Simulation rounds to run (1-10):
```

**User types**: `6` (6 ticks, interval=3, so 2 refreshes at ticks 3 and 6)

```
  [TICK] Timer counter = 1
  [TICK] Timer counter = 2
  [TICK] Timer counter = 3
  [ISR]  Timer interrupt fired -> refreshing election display...

[... displayResults output appears here ...]

  [TICK] Timer counter = 4
  [TICK] Timer counter = 5
  [TICK] Timer counter = 6
  [ISR]  Timer interrupt fired -> refreshing election display...

[... displayResults output appears here ...]

  [DONE] Live simulation complete.
============================================================
```

**Modulo trace** (interval = 3):
- Tick 1: `1 mod 3 = 1` → no refresh
- Tick 2: `2 mod 3 = 2` → no refresh
- Tick 3: `3 mod 3 = 0` → **REFRESH** (ISR fires)
- Tick 4: `4 mod 3 = 1` → no refresh
- Tick 5: `5 mod 3 = 2` → no refresh
- Tick 6: `6 mod 3 = 0` → **REFRESH** (ISR fires)

---

## Step 11 — Exit

**User types**: `0` at main menu

```
  Goodbye! Thank you for using the MIPS Voting System.
```

Program terminates via syscall 10.

---

## Complete Election Scenario Summary

| Action | Input | `vote_counts` | `total_votes` |
|---|---|---|---|
| Start | — | [0,0,0,0,0] | 0 |
| Vote Alice | 1 | [1,0,0,0,0] | 1 |
| Vote Alice | 1 | [2,0,0,0,0] | 2 |
| Vote Bob | 2 | [2,1,0,0,0] | 3 |
| Vote Carol | 3 | [2,1,1,0,0] | 4 |
| Vote Alice | 1 | [3,1,1,0,0] | 5 |
| Vote Eva | 5 | [3,1,1,0,1] | 6 |
| Stats | 3 | max=3, min=0, avg=1, top=Alice, share=50% | 6 |
| Winner | 4 | Alice declared winner | 6 |
| MMIO vote David | 6 + 2 + 4 | [3,1,1,1,1] | 7 |
| Reset | 5 + 1 | [0,0,0,0,0] | 0 |
| Exit | 0 | — | — |
