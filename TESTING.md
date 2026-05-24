# Testing Section — Voting System Simulator

> Test scenarios, expected results, and verification steps. Run these in MARS to validate all modules.

---

## Testing Philosophy

Since this is a MIPS Assembly program (not a compiled language with unit test frameworks), testing is done by:
1. Running the program in MARS
2. Providing specific input sequences
3. Observing console output
4. Verifying the MARS Data Segment viewer shows correct memory values

---

## Test Suite

### TEST GROUP 1 — Input Validation

---

#### T1.1 — Invalid Menu Choice (too low)

**Steps**:
1. Run program
2. At `>> Enter choice:` type: `-1`

**Expected output**:
```
  [!] Invalid choice. Please enter 0-7.
```
Menu re-displays. No crash.

**Memory check**: No changes to `vote_counts` or `total_votes`.

---

#### T1.2 — Invalid Menu Choice (too high)

**Steps**: Type `8` at menu

**Expected**: Error message, menu re-displays.

---

#### T1.3 — Invalid Candidate (too low)

**Steps**:
1. Select option 1 (Cast Vote)
2. At candidate prompt type: `0`

**Expected**:
```
  [!] Invalid candidate. Choose 1-5.
```
Returns to menu. `vote_counts` unchanged.

---

#### T1.4 — Invalid Candidate (too high)

**Steps**: Option 1, then type `6`

**Expected**: Error message. No memory change.

---

#### T1.5 — Invalid MMIO Terminal ID

**Steps**:
1. Select option 6 (MMIO)
2. At terminal prompt type: `4`

**Expected**:
```
  [!] Invalid terminal ID. Choose 1-3.
```

---

#### T1.6 — Invalid MMIO Vote

**Steps**:
1. Select option 6
2. Enter terminal: `1`
3. Enter vote: `0`

**Expected**:
```
  [!] Invalid vote value. Must be 1-5.
```

---

### TEST GROUP 2 — Vote Casting

---

#### T2.1 — Single Vote for Each Candidate

**Steps**: Cast exactly one vote for each of candidates 1, 2, 3, 4, 5.

**Expected**: `vote_counts = [1, 1, 1, 1, 1]`, `total_votes = 5`

**Verify in MARS Data Segment**: All 5 words in `vote_counts` show value `1`.

---

#### T2.2 — Multiple Votes for One Candidate

**Steps**: Cast 10 votes all for candidate 1 (Alice).

**Expected**: `vote_counts = [10, 0, 0, 0, 0]`, `total_votes = 10`

---

#### T2.3 — Vote Count Accumulates Correctly

**Steps**:
- Vote Alice 3 times
- Vote Bob 1 time
- Vote Carol 2 times

**Expected**: `vote_counts = [3, 1, 2, 0, 0]`, `total_votes = 6`

**View Results output**:
```
  Candidate : Alice Johnson
  Votes     : 3 votes
  Chart     : ###

  Candidate : Bob Smith
  Votes     : 1 votes
  Chart     : #

  Candidate : Carol Williams
  Votes     : 2 votes
  Chart     : ##

  Candidate : David Brown
  Votes     : 0 votes
  Chart     :

  Candidate : Eva Martinez
  Votes     : 0 votes
  Chart     :
```

---

### TEST GROUP 3 — Statistics Module

---

#### T3.1 — Statistics with No Votes

**Steps**:
1. Start program (all zeros)
2. Select option 3 (Statistics)

**Expected**:
```
  Candidates       : 5
  Total Votes      : 0 votes
  Highest Votes    : 0 votes
  Lowest Votes     : 0 votes
  Average Votes    : 0 votes
  Leading Candidate: Alice Johnson
  Top Vote Share   : 0%
```
Note: Alice is leader by default (index 0) when all are tied at 0.

---

#### T3.2 — Statistics with Known Values

**Setup**: `vote_counts = [4, 2, 6, 1, 3]` (cast manually)

**Expected**:
```
  Highest Votes    : 6 votes
  Lowest Votes     : 1 votes
  Average Votes    : 3 votes
  Leading Candidate: Carol Williams
  Top Vote Share   : 37%
```

**Calculations**:
- max = 6 (Carol)
- min = 1 (David)
- sum = 4+2+6+1+3 = 16
- average = 16 / 5 = 3 (integer)
- percent = (6 × 100) / 16 = 600/16 = 37 (integer)

---

#### T3.3 — All Same Votes

**Setup**: All candidates with 2 votes each. `vote_counts = [2, 2, 2, 2, 2]`

**Expected**:
```
  Highest Votes    : 2 votes
  Lowest Votes     : 2 votes
  Average Votes    : 2 votes
  Leading Candidate: Alice Johnson
  Top Vote Share   : 20%
```

Note: Alice is leader because she was seeded as the initial max (index 0 wins ties in Phase 1 scan).

---

### TEST GROUP 4 — Winner Declaration

---

#### T4.1 — Winner with No Votes

**Steps**: Select option 4 with no votes cast.

**Expected**:
```
  [!] No votes have been cast yet.
```

---

#### T4.2 — Clear Single Winner

**Setup**: `vote_counts = [5, 2, 3, 1, 4]`

**Expected**:
```
  *** WINNER: Alice Johnson ***
  With: 5 votes
```

---

#### T4.3 — Two-Way Tie

**Setup**: `vote_counts = [4, 2, 4, 1, 3]`

**Expected**:
```
  *** TIE! Multiple candidates share 4 votes ***
  Tied -> Alice Johnson
  Tied -> Carol Williams
```

---

#### T4.4 — Five-Way Tie

**Setup**: `vote_counts = [3, 3, 3, 3, 3]`

**Expected**:
```
  *** TIE! Multiple candidates share 3 votes ***
  Tied -> Alice Johnson
  Tied -> Bob Smith
  Tied -> Carol Williams
  Tied -> David Brown
  Tied -> Eva Martinez
```

---

#### T4.5 — Last Candidate Wins

**Setup**: `vote_counts = [0, 0, 0, 0, 9]` (only Eva voted for)

**Expected**:
```
  *** WINNER: Eva Martinez ***
  With: 9 votes
```

---

### TEST GROUP 5 — Reset Election

---

#### T5.1 — Reset Cancellation

**Steps**:
1. Cast several votes
2. Select option 5 (Reset)
3. At confirmation prompt, type `0`

**Expected**:
```
  [CANCELLED] Reset aborted. Data preserved.
```
**Verify**: `vote_counts` unchanged, `total_votes` unchanged.

---

#### T5.2 — Full Reset

**Setup**: `vote_counts = [3, 1, 2, 0, 1]`, `total_votes = 7`

**Steps**:
1. Select option 5
2. Type `1` to confirm

**Expected**:
```
  Clearing index [0] -> 0
  Clearing index [1] -> 0
  Clearing index [2] -> 0
  Clearing index [3] -> 0
  Clearing index [4] -> 0

  [RESET COMPLETE] All data cleared. Election reset.
```

**Verify in Data Segment**: All `vote_counts` = 0. `total_votes` = 0.

---

#### T5.3 — Post-Reset Statistics

After reset, select option 3:

**Expected**: All statistics show 0. Same as T3.1.

---

#### T5.4 — Post-Reset Winner

After reset, select option 4:

**Expected**:
```
  [!] No votes have been cast yet.
```

---

### TEST GROUP 6 — MMIO Simulation

---

#### T6.1 — Full MMIO Walk-Through

**Steps**:
1. Select option 6
2. Enter terminal: `1`
3. Enter vote: `3` (Carol)

**Expected sequence**:
```
  [MMIO] Writing 0x01 to Control Register (0xFFFF0000)...
  [MMIO] Terminal 1 -> STATUS: ACTIVE
  [MMIO] Enter vote for this terminal (1-5): 3
  [MMIO] Writing vote value to Data Register (0xFFFF0004)...
  [MMIO] Status Register (0xFFFF0008) -> COMPLETE. Vote committed.
  [MMIO] Terminal 1 -> STATUS: COMPLETE
```

**Memory check**: `vote_counts[2]` (Carol) incremented by 1. `mmio_data_reg` = 3. `mmio_stat_reg` = 3.

---

### TEST GROUP 7 — Live Update

---

#### T7.1 — 3 Rounds, Interval 3

**Steps**:
1. Select option 7
2. Enter: `3` (3 rounds)

**Expected**:
```
  [TICK] Timer counter = 1
  [TICK] Timer counter = 2
  [TICK] Timer counter = 3
  [ISR]  Timer interrupt fired -> refreshing election display...
  [... election results displayed ...]

  [DONE] Live simulation complete.
```

Refresh fires once (at tick 3 because 3 mod 3 = 0).

---

#### T7.2 — 9 Rounds, Interval 3

**Steps**: Select option 7, enter `9`

**Expected**: 9 tick lines, 3 ISR refreshes (at ticks 3, 6, 9).

---

#### T7.3 — Boundary: Enter 0 (invalid, clamped to 1)

**Steps**: Enter `0` at rounds prompt

**Expected**: Program runs 1 round (clamped). One tick line, no refresh (1 mod 3 ≠ 0).

---

### TEST GROUP 8 — Edge Cases

---

#### T8.1 — Zero Total Votes in Statistics (no division by zero)

**Steps**: Select Statistics immediately after start.

**Expected**: No crash. Top vote share shows 0% (guarded division).

---

#### T8.2 — Zero Total Votes in Winner (early return)

**Steps**: Select Winner immediately after start.

**Expected**: "No votes have been cast yet." — no crash, no garbage output.

---

#### T8.3 — Exit from Menu

**Steps**: Type `0` at main menu.

**Expected**:
```
  Goodbye! Thank you for using the MIPS Voting System.
```
Program ends cleanly via `syscall 10`.

---

## Test Results Summary Table

| Test | Module | Scenario | Pass/Fail |
|---|---|---|---|
| T1.1 | Validation | Invalid menu -1 | ⬜ |
| T1.2 | Validation | Invalid menu 8 | ⬜ |
| T1.3 | Validation | Vote 0 | ⬜ |
| T1.4 | Validation | Vote 6 | ⬜ |
| T1.5 | MMIO | Terminal 4 | ⬜ |
| T1.6 | MMIO | Vote 0 in terminal | ⬜ |
| T2.1 | castVote | One vote each | ⬜ |
| T2.2 | castVote | 10 votes Alice | ⬜ |
| T2.3 | castVote | Accumulation 3+1+2 | ⬜ |
| T3.1 | Statistics | No votes | ⬜ |
| T3.2 | Statistics | Known values | ⬜ |
| T3.3 | Statistics | All equal | ⬜ |
| T4.1 | Winner | No votes | ⬜ |
| T4.2 | Winner | Single winner | ⬜ |
| T4.3 | Winner | Two-way tie | ⬜ |
| T4.4 | Winner | Five-way tie | ⬜ |
| T4.5 | Winner | Last candidate wins | ⬜ |
| T5.1 | Reset | Cancellation | ⬜ |
| T5.2 | Reset | Full reset | ⬜ |
| T5.3 | Reset | Post-reset stats | ⬜ |
| T5.4 | Reset | Post-reset winner | ⬜ |
| T6.1 | MMIO | Full walk-through | ⬜ |
| T7.1 | Timer | 3 rounds | ⬜ |
| T7.2 | Timer | 9 rounds, 3 refreshes | ⬜ |
| T7.3 | Timer | Boundary clamp | ⬜ |
| T8.1 | Edge | Stats / no div zero | ⬜ |
| T8.2 | Edge | Winner / no votes | ⬜ |
| T8.3 | Edge | Clean exit | ⬜ |

> Mark ✅ (pass) or ❌ (fail with notes) as you test each scenario.

---

## How to View Memory During Testing

1. Run MARS → **Tools → Data Segment**
2. Set Address format to `Hexadecimal`
3. Set Value format to `Decimal`
4. Scroll to find `vote_counts` (around offset from data start)
5. Cast votes and watch values update live

Alternatively, add a breakpoint (right-click a line in MARS Text Segment) to pause and inspect registers and memory at any point.
